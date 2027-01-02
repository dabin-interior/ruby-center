# encoding: UTF-8
# 설치센터 사용 등록: 컴퓨터마다 다른 기기 코드를 보여 주고, 판매자가 그 코드에 서명해 준 키로만 풀린다.
# 키는 판매자만 가진 비밀 열쇠로 서명한 것이고, 여기에는 확인용 공개 열쇠만 들어 있다 (이 파일을 봐도 키를 만들 수 없다).
require 'sketchup.rb'
require 'digest'
require 'base64'
require 'openssl'
require 'fileutils'

module DabinCenter
  module Lic
    PUB = <<-PEM.gsub(/^\s+/, '') unless defined?(PUB)
-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEgOsW7GInawyx0BZsOwos2MLIzSJ+
z4yx8ziMGi++7lmVD2WpP/b/6SX04eSmCenGC4vAXTmWm5D2T0sjH2i0gQ==
-----END PUBLIC KEY-----
    PEM
    PRODUCT = 'DABIN_CENTER' unless defined?(PRODUCT)
    DICT = 'DabinCenter_Lic' unless defined?(DICT)
    KAKAO = 'https://open.kakao.com/o/s24YOn2i' unless defined?(KAKAO)      # 구매 문의 (카카오톡 오픈채팅)
    TRIAL_MAX = 26 * 3600 unless defined?(TRIAL_MAX)                       # 체험 키는 24시간짜리다: 남은 시간이 이보다 길게 보이면 컴퓨터 시계가 뒤로 돌아간 것

    # 이 컴퓨터만의 원재료 (컴퓨터 이름 + 사용자 + CPU). 재부팅해도 바뀌지 않는 값들만 쓴다
    def self.raw
      parts = [ENV['COMPUTERNAME'], ENV['USERNAME'] || ENV['USER'], ENV['PROCESSOR_IDENTIFIER']].map { |v| v.to_s.strip }
      s = parts.join('|')
      s = (Sketchup.respond_to?(:os_language) ? Sketchup.os_language.to_s : 'x') if s.gsub('|', '').empty?
      s
    end

    # 고객에게 보여 주는 기기 코드 (XXXX-XXXX-XXXX)
    def self.machine_code
      hex = Digest::SHA256.hexdigest('DBCT-MC|' + raw).upcase
      (0...3).map { |i| hex[i * 4, 4] }.join('-')
    end

    def self.message
      PRODUCT + '|' + machine_code.gsub(/[^A-Z0-9]/, '')
    end

    # 키는 두 가지다.
    #   묶음 키  : 서명만 있는 것 (86자). 모든 루비를 쓸 수 있다.
    #   낱개 키  : '루비이름,루비이름.서명' 꼴. 앞에 적힌 루비만 쓸 수 있다 (이름은 dabin_ 을 뺀 것, 예: jungmun,doorfit)
    # 서명한 글: 묶음 = 'DABIN_CENTER|기기코드',  낱개 = 'DABIN_CENTER|기기코드|루비이름,루비이름'
    def self.clean(key)
      key.to_s.gsub(/[^A-Za-z0-9_\-.,]/, '')
    end

    # 체험 키: 't끝나는시각(초).서명' — 모든 루비를 끝나는 시각까지만 쓸 수 있다. 서명한 글 = 'DABIN_CENTER|기기코드|TRIAL|끝나는시각'
    # 돌려주는 값: 끝나는 시각(초). 체험 키가 아니면 nil
    def self.trial_exp(key)
      m = clean(key).match(/\At(\d{9,11})\.[A-Za-z0-9_\-]{80,}\z/)
      m ? m[1].to_i : nil
    end
    # 체험 기간이 남아 있는가. 컴퓨터 시계를 뒤로 돌린 것 같으면 끝난 것으로 본다
    def self.trial_live?(exp)
      now = Time.now.to_i
      seen = Sketchup.read_default(DICT, 'seen', 0).to_i
      return false if now < seen - 600
      Sketchup.write_default(DICT, 'seen', now) if now > seen + 300
      now < exp && exp - now <= TRIAL_MAX
    rescue StandardError
      Time.now.to_i < exp
    end
    # [루비 목록(묶음 · 체험이면 nil), 서명 글자]
    def self.split(key)
      k = clean(key)
      return [nil, k.split('.', 2)[1].to_s] if trial_exp(k)
      return [nil, k] unless k.include?('.')
      list, sig = k.split('.', 2)
      [list.to_s.split(',').map { |x| x.strip.downcase }.reject(&:empty?).uniq.sort, sig.to_s]
    end

    def self.valid?(key)
      exp = trial_exp(key)
      return false if exp && !trial_live?(exp)
      signed?(key)
    end
    # 서명이 이 컴퓨터 것으로 맞는가 (체험 키의 기간은 보지 않는다)
    def self.signed?(key)
      exp = trial_exp(key)
      list, k = split(key)
      return false if k.length < 80 || (list && list.empty?)
      rawsig = Base64.urlsafe_decode64(k + '=' * ((4 - k.length % 4) % 4))
      return false unless rawsig.bytesize == 64
      r = OpenSSL::BN.new(rawsig[0, 32].unpack1('H*'), 16); s = OpenSSL::BN.new(rawsig[32, 32].unpack1('H*'), 16)
      der = OpenSSL::ASN1::Sequence.new([OpenSSL::ASN1::Integer.new(r), OpenSSL::ASN1::Integer.new(s)]).to_der
      msg = if exp then "#{message}|TRIAL|#{exp}"
            elsif list then "#{message}|#{list.join(',')}"
            else message
            end
      OpenSSL::PKey.read(PUB).dsa_verify_asn1(OpenSSL::Digest::SHA256.digest(msg), der) ? true : false
    rescue StandardError
      false
    end

    # 키는 스케치업 설정에 넣어 두고, 같은 것을 파일로도 한 벌 더 둔다.
    # (스케치업이 비정상 종료되거나 창을 여러 개 띄웠다 닫으면 설정이 저장되지 않아 키가 사라질 수 있다 → 파일에서 되살린다)
    # 키는 여러 개를 가질 수 있다(';' 로 이어 둔다): 낱개로 산 사람이 루비를 더 사면 추가분 키만 더 넣으면 된다.
    def self.keyfile
      File.join((ENV['APPDATA'] || Dir.home).to_s.tr('\\', '/'), 'SketchUp', 'ruby_center_key.txt')
    end

    def self.file_raw
      f = keyfile
      File.exist?(f) ? File.read(f, encoding: 'UTF-8').to_s : ''
    rescue StandardError
      ''
    end

    def self.write_file(keys)
      f = keyfile
      FileUtils.mkdir_p(File.dirname(f))
      File.write(f, keys.to_s)
    rescue StandardError
      nil
    end

    # 글에서 키들을 떼어 낸다
    def self.list_of(str)
      str.to_s.split(/[;|\s]+/).map { |k| clean(k) }.reject(&:empty?).uniq
    end

    # 이 컴퓨터에 맞는 키들만 ';' 로 이은 글 (없으면 빈 글). 설정에 없으면 파일에서 되살린다
    def self.stored
      raw = Sketchup.read_default(DICT, 'key', '').to_s
      return @st_val if @st_raw == raw && @st_val && !@st_val.empty?
      ks = list_of(raw).select { |k| valid?(k) }
      if ks.empty?
        ks = list_of(file_raw).select { |k| valid?(k) }
        unless ks.empty?
          raw = ks.join(';')
          Sketchup.write_default(DICT, 'key', raw)        # 설정에서 사라졌으면 파일의 키로 되살린다
        end
      end
      @st_raw = raw
      @st_val = ks.join(';')
    end

    def self.ok?
      if @ok.nil? || @ok == false
        k = stored
        @ok = !k.empty?
        write_file(k) if @ok && list_of(file_raw).join(';') != k     # 이미 등록해 둔 컴퓨터도 파일 한 벌을 만들어 둔다
      end
      @ok
    end

    # 가진 키들로 쓸 수 있는 루비 목록 (dabin_ 붙은 이름). 묶음 키가 하나라도 있으면 nil = 전부
    def self.products
      return nil unless ok?
      lists = list_of(stored).map { |k| split(k)[0] }
      return nil if lists.any?(&:nil?)
      lists.flatten.uniq.map { |x| "dabin_#{x}" }
    end

    # 이 루비를 쓸 수 있는가 (설치센터 자신은 등록만 되어 있으면 된다)
    def self.allowed?(id)
      return false unless ok?
      @prod_for = nil unless @prod_key == stored
      unless @prod_for
        @prod_key = stored
        @prod_for = [products]
      end
      list = @prod_for[0]
      list.nil? || id.to_s == 'dabin_center' || list.include?(id.to_s)
    end

    # 키 넣기: 묶음 키면 그것 하나로 바꾸고, 낱개 키면 전에 넣은 낱개 키들에 더한다(전에 산 루비는 그대로 열려 있다).
    # 묶음 키가 들어 있던 컴퓨터에 낱개 키를 넣으면 낱개 키로 바뀐다
    def self.save(key)
      k = clean(key)
      return unless valid?(k)
      keep = if trial_exp(k) then list_of(stored).reject { |q| trial_exp(q) }      # 체험 키: 전에 산 키는 그대로 둔다
             elsif split(k)[0].nil? then []
             else list_of(stored).reject { |q| split(q)[0].nil? }
             end
      joined = (keep + [k]).uniq.join(';')
      Sketchup.write_default(DICT, 'key', joined)
      write_file(joined)
      @ok = nil
      @prod_for = nil
      @st_raw = nil
    end

    # 넣어 둔 체험 키가 있는가: :live(쓰는 중) · :over(기간이 끝남) · nil(체험 키 없음)
    def self.trial_state
      ks = (list_of(Sketchup.read_default(DICT, 'key', '').to_s) + list_of(file_raw)).uniq.select { |k| trial_exp(k) && signed?(k) }
      return nil if ks.empty?
      ks.any? { |k| trial_live?(trial_exp(k)) } ? :live : :over
    rescue StandardError
      nil
    end
    # 쓰는 중인 체험 키의 끝나는 시각 (없으면 nil)
    def self.trial_end
      list_of(stored).map { |k| trial_exp(k) }.compact.max
    rescue StandardError
      nil
    end
    # 체험 기간이 끝났음을 알리는 창: 구매 문의(카카오톡) 버튼이 있다
    def self.trial_over_dialog
      return if @over_dlg && @over_dlg.visible?
      dlg = UI::HtmlDialog.new(dialog_title: '체험 기간 종료', preferences_key: 'DabinCenterTrialOver', width: 420, height: 250, resizable: false, style: UI::HtmlDialog::STYLE_DIALOG)
      dlg.set_html(<<-HTML)
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
body{margin:0;padding:22px;font-family:'Malgun Gothic',sans-serif;font-size:13px;color:#222;background:#f4f4f4;text-align:center}
h3{margin:4px 0 10px;font-size:17px}p{margin:0 0 18px;color:#444;line-height:1.6}
button{font-size:14px;font-weight:bold;padding:11px 18px;border-radius:6px;cursor:pointer;border:1px solid #f7d600;background:#fee500;color:#191600}
button.ghost{background:#fff;color:#555;border-color:#bbb;font-weight:normal;margin-left:6px}
</style></head><body>
<h3>체험 기간이 끝났습니다</h3>
<p>24시간 체험이 끝나 루비가 꺼졌습니다.<br>계속 쓰시려면 구매 문의를 남겨 주세요.</p>
<button onclick="sketchup.kakao()">구매 문의 (카카오톡)</button><button class="ghost" onclick="sketchup.shut()">닫기</button>
</body></html>
      HTML
      dlg.add_action_callback('kakao') { |_c| UI.openURL(KAKAO) }
      dlg.add_action_callback('shut') { |_c| dlg.close }
      dlg.center
      dlg.show
      @over_dlg = dlg
    rescue StandardError
      nil
    end
    # 스케치업을 켤 때 한 번: 체험이 끝났으면 알림 창을 띄우고, 쓰는 중이면 끝나는 시각에 알림 창이 뜨게 맞춰 둔다
    def self.trial_watch
      return if @watching
      @watching = true
      UI.start_timer(3.0, false) do
        begin
          st = trial_state
          if st == :over && !ok?
            trial_over_dialog
          elsif st == :live && (te = trial_end)
            left = te - Time.now.to_i
            UI.start_timer([left, 1].max, false) { trial_over_dialog unless list_of(stored).any? { |k| !trial_exp(k) } } if left < 2 * 86_400
          end
        rescue StandardError
          nil
        end
      end
    rescue StandardError
      nil
    end
    # 등록 창. 등록되면 blk 를 부른다
    # change = true: 이미 등록된 컴퓨터에서 새 키로 바꿔 넣을 때 (루비를 더 샀을 때)
    def self.show_dialog(change = false, &blk)
      mc = machine_code
      dlg = UI::HtmlDialog.new(dialog_title: '설치센터 사용 등록', preferences_key: 'DabinCenterLic', width: 460, height: 380, resizable: false, style: UI::HtmlDialog::STYLE_DIALOG)
      html = <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
body{margin:0;padding:18px;font-family:'Malgun Gothic',sans-serif;font-size:13px;color:#222;background:#f4f4f4}
h3{margin:0 0 4px;font-size:15px}.step{margin:12px 0}.lbl{color:#555;margin-bottom:4px}
.code{font-family:Consolas,monospace;font-size:17px;font-weight:bold;letter-spacing:1px;background:#fff;border:1px solid #ccc;border-radius:6px;padding:8px 10px;display:flex;justify-content:space-between;align-items:center}
button{font-size:12px;padding:4px 10px;border:1px solid #1a73e8;background:#1a73e8;color:#fff;border-radius:5px;cursor:pointer}button.ghost{background:#fff;color:#1a73e8}
textarea{width:100%;box-sizing:border-box;font-family:Consolas,monospace;font-size:13px;padding:8px;border:1px solid #bbb;border-radius:6px;height:70px;resize:none}
.act{width:100%;margin-top:10px;padding:10px;font-size:14px;font-weight:bold}.msg{margin-top:8px;font-size:12px;min-height:16px}
</style></head><body>
<h3>#{change ? '키 추가' : '설치센터 사용 등록'}</h3>
<div class="lbl">#{change ? '루비를 더 샀으면 아래 기기 코드를 판매자에게 보내고, 받은 키를 붙여 넣으세요. 전에 넣은 키는 그대로 유지됩니다.' : '아래 기기 코드를 복사해서 판매자에게 보내세요.'}</div>
<div class="step"><div class="code"><span id="mc">#{mc}</span><button class="ghost" onclick="copyMc()">복사</button></div></div>
<div class="step"><div class="lbl">판매자에게 받은 키를 붙여 넣으세요.</div><textarea id="key" autocomplete="off" spellcheck="false"></textarea></div>
<button class="act" onclick="go()">등록하기</button>
<div class="msg" id="msg"></div>
<script>
function copyMc(){var t=document.getElementById('mc').textContent;var a=document.createElement('textarea');a.value=t;document.body.appendChild(a);a.select();try{document.execCommand('copy');}catch(e){}document.body.removeChild(a);msg('기기 코드를 복사했습니다.',true);}
function go(){var k=document.getElementById('key').value.trim();if(!k){msg('키를 붙여 넣으세요.',false);return;}sketchup.activate(k);}
function msg(t,ok){var m=document.getElementById('msg');m.textContent=t;m.style.color=ok?'#188038':'#c0392b';}
window.result=function(ok,why){if(ok){msg('등록되었습니다.',true);setTimeout(function(){sketchup.done();},800);}else{msg(why||'키가 맞지 않습니다. 기기 코드와 키를 다시 확인해 주세요.',false);}};
</script></body></html>
      HTML
      dlg.set_html(html)
      dlg.add_action_callback('activate') do |_c, key|
        if valid?(key)
          save(key)
          @watching = nil
          trial_watch if trial_exp(key)                  # 체험 키: 끝나는 시각에 알림 창이 뜨게 맞춰 둔다
          dlg.execute_script('window.result(true)')
        elsif trial_exp(key) && signed?(key)
          dlg.execute_script("window.result(false,'체험 기간이 끝난 키입니다. 구매 문의는 설치센터의 안내 창을 이용해 주세요.')")
          trial_over_dialog
        else
          dlg.execute_script('window.result(false)')
        end
      end
      dlg.add_action_callback('done') do
        dlg.close
        blk.call if blk && ok?
      end
      dlg.center
      dlg.show
    end
  end
end

DabinCenter::Lic.trial_watch

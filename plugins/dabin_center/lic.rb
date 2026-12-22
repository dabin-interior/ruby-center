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

    # [루비 목록(묶음이면 nil), 서명 글자]
    def self.split(key)
      k = clean(key)
      return [nil, k] unless k.include?('.')
      list, sig = k.split('.', 2)
      [list.to_s.split(',').map { |x| x.strip.downcase }.reject(&:empty?).uniq.sort, sig.to_s]
    end

    def self.valid?(key)
      list, k = split(key)
      return false if k.length < 80 || (list && list.empty?)
      rawsig = Base64.urlsafe_decode64(k + '=' * ((4 - k.length % 4) % 4))
      return false unless rawsig.bytesize == 64
      r = OpenSSL::BN.new(rawsig[0, 32].unpack1('H*'), 16); s = OpenSSL::BN.new(rawsig[32, 32].unpack1('H*'), 16)
      der = OpenSSL::ASN1::Sequence.new([OpenSSL::ASN1::Integer.new(r), OpenSSL::ASN1::Integer.new(s)]).to_der
      msg = list ? "#{message}|#{list.join(',')}" : message
      OpenSSL::PKey.read(PUB).dsa_verify_asn1(OpenSSL::Digest::SHA256.digest(msg), der) ? true : false
    rescue StandardError
      false
    end

    # 키는 스케치업 설정에 넣어 두고, 같은 것을 파일로도 한 벌 더 둔다.
    # (스케치업이 비정상 종료되거나 창을 여러 개 띄웠다 닫으면 설정이 저장되지 않아 키가 사라질 수 있다 → 파일에서 되살린다)
    def self.keyfile
      File.join((ENV['APPDATA'] || Dir.home).to_s.tr('\\', '/'), 'SketchUp', 'ruby_center_key.txt')
    end

    def self.file_key
      f = keyfile
      File.exist?(f) ? clean(File.read(f, encoding: 'UTF-8')) : ''
    rescue StandardError
      ''
    end

    def self.write_file(key)
      f = keyfile
      FileUtils.mkdir_p(File.dirname(f))
      File.write(f, clean(key))
    rescue StandardError
      nil
    end

    def self.stored
      k = Sketchup.read_default(DICT, 'key', '').to_s
      return k if !k.empty? && (@ok == true || valid?(k))
      fk = file_key
      return k if fk.empty? || !valid?(fk)
      Sketchup.write_default(DICT, 'key', fk)          # 설정에서 사라졌으면 파일의 키로 되살린다
      fk
    end

    def self.ok?
      if @ok.nil? || @ok == false
        k = stored
        @ok = valid?(k)
        write_file(k) if @ok && file_key != clean(k)     # 이미 등록해 둔 컴퓨터도 파일 한 벌을 만들어 둔다
      end
      @ok
    end

    # 이 키로 쓸 수 있는 루비 목록 (dabin_ 붙은 이름). 묶음 키면 nil = 전부
    def self.products
      return nil unless ok?
      list, = split(stored)
      list && list.map { |x| "dabin_#{x}" }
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

    def self.save(key)
      Sketchup.write_default(DICT, 'key', clean(key))
      write_file(key) if valid?(key)
      @ok = nil
      @prod_for = nil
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
<h3>#{change ? '키 바꾸기' : '설치센터 사용 등록'}</h3>
<div class="lbl">#{change ? '루비를 더 사서 새 키를 받았으면 아래에 붙여 넣으세요. 새 키를 받을 때는 이 기기 코드를 판매자에게 보내세요.' : '아래 기기 코드를 복사해서 판매자에게 보내세요.'}</div>
<div class="step"><div class="code"><span id="mc">#{mc}</span><button class="ghost" onclick="copyMc()">복사</button></div></div>
<div class="step"><div class="lbl">판매자에게 받은 키를 붙여 넣으세요.</div><textarea id="key" autocomplete="off" spellcheck="false"></textarea></div>
<button class="act" onclick="go()">등록하기</button>
<div class="msg" id="msg"></div>
<script>
function copyMc(){var t=document.getElementById('mc').textContent;var a=document.createElement('textarea');a.value=t;document.body.appendChild(a);a.select();try{document.execCommand('copy');}catch(e){}document.body.removeChild(a);msg('기기 코드를 복사했습니다.',true);}
function go(){var k=document.getElementById('key').value.trim();if(!k){msg('키를 붙여 넣으세요.',false);return;}sketchup.activate(k);}
function msg(t,ok){var m=document.getElementById('msg');m.textContent=t;m.style.color=ok?'#188038':'#c0392b';}
window.result=function(ok){if(ok){msg('등록되었습니다.',true);setTimeout(function(){sketchup.done();},800);}else{msg('키가 맞지 않습니다. 기기 코드와 키를 다시 확인해 주세요.',false);}};
</script></body></html>
      HTML
      dlg.set_html(html)
      dlg.add_action_callback('activate') do |_c, key|
        if valid?(key)
          save(key)
          dlg.execute_script('window.result(true)')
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

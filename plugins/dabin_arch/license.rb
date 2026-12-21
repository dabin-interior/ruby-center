# encoding: UTF-8
# 다빈 아치게이트 라이선스: 기기마다 다른 코드를 만들고, 비밀값으로 서명한 키로만 잠금 해제한다
require 'sketchup'
require 'digest'

module DabinArch
  module License
    SECRET = 'DBJM-2026-1f9a7c4e-doormaker-x7Q2v-KEEP-SECRET'   # 키 생성기와 같은 값이어야 함. 이 값이 새면 누구나 키를 만들 수 있으니 반드시 암호화(.rbe) 후 배포
    PRODUCT = 'DABIN_ARCH'   # 루비마다 다른 코드. 다른 루비에 재사용할 땐 이 값과 SECRET만 그대로 두고 PRODUCT만 바꾼다
    DICT = 'DabinArch_Lic'

    # 이 컴퓨터만의 원재료 (컴퓨터 이름 + 사용자 + CPU). 재부팅해도 바뀌지 않는 값들만 쓴다
    def self.raw
      parts = [ENV['COMPUTERNAME'], ENV['USERNAME'] || ENV['USER'], ENV['PROCESSOR_IDENTIFIER']]
      parts = parts.map { |v| v.to_s.strip }
      s = parts.join('|')
      s = (Sketchup.respond_to?(:os_language) ? Sketchup.os_language.to_s : 'x') if s.gsub('|', '').empty?
      s
    end

    def self.fmt(hex, groups)
      hex = hex.upcase
      (0...groups).map { |i| hex[i * 4, 4] }.join('-')
    end

    # 고객에게 보여주는 기기 코드 (XXXX-XXXX-XXXX)
    def self.machine_code
      fmt(Digest::SHA256.hexdigest('DBJM-MC|' + raw), 3)
    end

    def self.norm(code)
      code.to_s.upcase.gsub(/[^A-Z0-9]/, '')
    end

    # 기기 코드에 대해 "정답" 라이선스 키 (XXXX-XXXX-XXXX-XXXX)
    def self.expected
      fmt(Digest::SHA256.hexdigest(SECRET + '|' + PRODUCT + '|' + norm(machine_code)), 4)
    end

    def self.valid?(key)
      norm(key) == norm(expected)
    end

    def self.stored
      Sketchup.read_default(DICT, 'key', '').to_s
    end

    def self.ok?
      valid?(stored)
    end

    def self.save(key)
      Sketchup.write_default(DICT, 'key', norm(key))
    end

    # 라이선스 입력 창. 해제되면 true
    def self.require_license
      return true if ok?
      show_dialog
      ok?
    end

    def self.show_dialog
      mc = machine_code
      dlg = UI::HtmlDialog.new(dialog_title: '아치게이트 라이선스',
                               preferences_key: 'DabinArchLic',
                               width: 420, height: 320, resizable: false,
                               style: UI::HtmlDialog::STYLE_DIALOG)
      html = <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
body{margin:0;padding:18px;font-family:'Malgun Gothic',sans-serif;font-size:13px;color:#222;background:#f4f4f4}
h3{margin:0 0 4px;font-size:15px}
.step{margin:12px 0}
.lbl{color:#555;margin-bottom:4px}
.code{font-family:Consolas,monospace;font-size:17px;font-weight:bold;letter-spacing:1px;background:#fff;border:1px solid #ccc;border-radius:6px;padding:8px 10px;display:flex;justify-content:space-between;align-items:center}
button{font-size:12px;padding:4px 10px;border:1px solid #1a73e8;background:#1a73e8;color:#fff;border-radius:5px;cursor:pointer}
button.ghost{background:#fff;color:#1a73e8}
input{width:100%;box-sizing:border-box;font-family:Consolas,monospace;font-size:16px;letter-spacing:1px;padding:8px;border:1px solid #bbb;border-radius:6px;text-transform:uppercase}
.act{width:100%;margin-top:10px;padding:10px;font-size:14px;font-weight:bold}
.msg{margin-top:8px;font-size:12px;min-height:16px}
</style></head><body>
<h3>아치게이트 사용 등록</h3>
<div class="lbl">아래 기기 코드를 복사해서 판매자에게 보내세요.</div>
<div class="step"><div class="code"><span id="mc">#{mc}</span><button class="ghost" onclick="copyMc()">복사</button></div></div>
<div class="step">
  <div class="lbl">판매자에게 받은 라이선스 키를 입력하세요.</div>
  <input id="key" placeholder="XXXX-XXXX-XXXX-XXXX" autocomplete="off">
</div>
<button class="act" onclick="go()">등록하기</button>
<div class="msg" id="msg"></div>
<script>
function copyMc(){ var t=document.getElementById('mc').textContent; navigator.clipboard && navigator.clipboard.writeText(t); document.getElementById('msg').textContent='기기 코드를 복사했습니다.'; document.getElementById('msg').style.color='#1a73e8'; }
function go(){ var k=document.getElementById('key').value.trim(); if(!k){ msg('키를 입력하세요.', false); return; } sketchup.activate(k); }
function msg(t, ok){ var m=document.getElementById('msg'); m.textContent=t; m.style.color = ok ? '#188038' : '#c0392b'; }
window.result = function(ok){ if(ok){ msg('등록되었습니다. 창을 닫고 사용하세요.', true); setTimeout(function(){ sketchup.done(); }, 900); } else { msg('키가 맞지 않습니다. 기기 코드와 키를 다시 확인하세요.', false); } }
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
      dlg.add_action_callback('done') { dlg.close }
      dlg.center
      dlg.show
    end
  end
end

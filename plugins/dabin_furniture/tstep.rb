# encoding: utf-8
# 주방 키큰장 단계 화면 (① 종류 → ② 안쪽 구성 → ③ 문 짝수 → ④ 몰딩 → ⑤ 옆 마감) — 단계마다 앞에서 본 그림에 그 단계가 바꾸는 자리를 주황색으로 보여 준다.
#   계산 · 만들기 · 설정 저장은 지금 있는 키큰장(Tall)을 그대로 쓴다. 이 파일은 창만 바꾼다.
require 'json'

module DabinFurniture
  module TStep
    DICT = 'DabinFurniture' unless defined?(DICT)
    remove_const(:VER) if const_defined?(:VER)
    VER = '2026-12-31e'.freeze

    def self.tool_for(box)
      return nil unless box.is_a?(Hash) && box[:plan].is_a?(Hash)
      Tool.new(box)
    rescue StandardError => e
      DabinFurniture.log("키큰장 단계 화면 열기 오류: #{e.class}: #{e.message}")
      nil
    end

    class Tool < DabinFurniture::Tall::Tool
      TL = DabinFurniture::Tall unless defined?(TL)

      def initialize(box)
        super
        @open = 1
      end

      def activate
        @view = Sketchup.active_model.active_view
        @sense = TL.sense(Sketchup.active_model, plan, @box[:d])
        DabinFurniture::Hub.enter(self)
        DabinFurniture::Hub.box = @box
        Panel.show(self)
        help
        @view.invalidate
        DabinFurniture.log("키큰장 단계: 박스 #{plan[:w].round}×#{@box[:h].round}×#{@box[:d].round} 설정창 띄움 (#{VER})")
      rescue StandardError => e
        DabinFurniture.log("키큰장 단계 도구 켜기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      end

      def deactivate(view)
        @done = true
        Panel.drop(self)
        DabinFurniture::Hub.idle_page if DabinFurniture::Hub.mode == 'tall'      # 창은 그대로 두고 기다리는 화면으로만 바꾼다 (닫았다 다시 띄우면 깜빡인다)
        DabinFurniture::Hub.leave(self)
        view.invalidate
      end

      def back
        @done = true
        DabinFurniture::Hub.box = nil
        Sketchup.active_model.select_tool(DabinFurniture::BoxTool.new)
      end

      def changed
        Panel.push(self)
        (@view || Sketchup.active_model.active_view).invalidate
      end

      def done?; @done || @made ? true : false; end

      def tstate
        st = TL::Panel.state(self)
        fin = if Sketchup.read_default(DICT, 'tall_side', 'ep').to_s == 'sur' then 'sur'
              elsif DabinFurniture.round?(:l) || DabinFurniture.round?(:r) then 'round'
              else Sketchup.read_default(DICT, 'ep_side', 'front').to_s == 'back' ? 'back' : 'front'
              end
        st.merge(open: @open, ver: VER, fin: fin, rad: DabinFurniture.round_r.round, rads: DabinFurniture::ROUND_RADS.map(&:round), gsh: Sketchup.read_default(DICT, 'tall_gsh', 0).to_i, lows: TL::LOWS, doors: (st[:info] || {})[:doors])
      end

      def tcmd(s)
        s = s.to_s
        put = lambda { |h| TL::Panel.store(h.to_json) }
        case s
        when /\Aopen:(\d)\z/ then @open = $1.to_i
        when /\Akind:(func|bar|glass)\z/ then put.call('kind' => $1)
        when /\Alow:(\w+)\z/ then put.call('low' => $1)
        when /\Adn:(-?1)\z/ then step($1.to_i); return
        when 'dn:auto' then Sketchup.write_default(DICT, 'tall_dn', 0)
        when /\Amould:(in|none)\z/ then put.call('mould' => $1)
        when /\Aep:([lr]):([01])\z/ then put.call("ep_#{$1}" => $2)
        when /\Ashelves:(\d)\z/ then put.call('shelves' => $1.to_i)
        when /\Agsh:(\d)\z/ then Sketchup.write_default(DICT, 'tall_gsh', $1.to_i)          # 유리장 선반 수 (0 = 자동)
        when /\Afin:(front|back|sur|round)\z/                 # 옆 마감 종류: EP 문 앞 · EP 문 뒤 · 서라운딩 · 라운드 (EP 자리 · 라운드는 모든 가구 공통 설정)
          k = $1
          Sketchup.write_default(DICT, 'tall_side', k == 'sur' ? 'sur' : 'ep')
          Sketchup.write_default(DICT, 'ep_side', k) if %w[front back].include?(k)
          %w[round_l round_r].each { |q| Sketchup.write_default(DICT, q, k == 'round' ? 1 : 0) }
        when /\Arad:(\d+)\z/ then Sketchup.write_default(DICT, 'round_rad', $1.to_i) if DabinFurniture::ROUND_RADS.include?($1.to_f)
        when /\Abin:(flap|shelf)\z/ then put.call('bin' => $1)
        when /\Abside:(none|l|r)\z/ then put.call('bside' => $1)
        when /\Arobo:(.*)\z/m then put.call('robo' => $1)
        when 'reset' then put.call('reset' => 1)
        else return
        end
        changed
      rescue StandardError => e
        DabinFurniture.log("키큰장 단계 오류 (#{s}): #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      end
    end

    module Panel
      KEY = 'DabinFurnitureTStep'.freeze unless defined?(KEY)

      def self.drop(tool); @tool = nil if @tool.equal?(tool); end

      def self.push(t)
        return unless @dlg && @dlg.visible? && @tool.equal?(t) && DabinFurniture::Hub.owner == KEY
        @dlg.execute_script("setS(#{t.tstate.to_json})")
      rescue StandardError => e
        DabinFurniture.log("키큰장 단계: 화면 보내기 오류: #{e.class}: #{e.message}")
      end

      def self.html(t)
        HTML.sub('<!--TABS-->') { DabinFurniture::Hub.tabs_html('tall') }.sub('/*STATE*/') { "setS(#{t.tstate.to_json});" }
      end

      def self.show(t)
        @tool = t
        d = DabinFurniture::Hub.dialog(dialog_title: '가구 - 주방 키큰장', preferences_key: KEY, width: 760, height: 860, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        @dlg = d
        live = lambda { x = @tool; x.is_a?(Tool) && !x.done? ? x : nil }
        d.add_action_callback('step') { |_c, s| (x = live.call) && x.tcmd(s) }
        d.add_action_callback('jslog') { |_c, m| DabinFurniture.log("키큰장 단계 창: #{m.to_s[0, 300]}") }
        d.add_action_callback('tab') { |_c, tb| DabinFurniture::Hub.switch(tb) }
        d.add_action_callback('space') { |_c| DabinFurniture::Hub.space }
        d.add_action_callback('apply') { |_c| (x = live.call) && x.commit }
        d.add_action_callback('cancel') { |_c| (x = @tool) && x.cancel }
        d.set_html(html(t))
        d.set_on_closed { x = @tool; x.closed if x }
        DabinFurniture::Hub.present(d)
      rescue StandardError => e
        DabinFurniture.log("키큰장 단계 설정창 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      end

      remove_const(:HTML) if const_defined?(:HTML)
      HTML = <<-'HTML'
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
html,body{overflow-y:auto}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;font-size:13px}
.head{padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.head span{font-size:12px;font-weight:normal;color:#7a8494;margin-left:8px}
.chips{display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.chips button{border:1px solid #cfd6e0;background:#fff;border-radius:16px;padding:6px 12px;font-family:inherit;font-size:13px;cursor:pointer}
.chips button.on{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.line{display:flex;align-items:center;gap:8px;margin-bottom:8px}.line:last-child{margin-bottom:0}
.line>b{font-weight:normal;color:#4a5564;white-space:nowrap;min-width:64px}
.num{min-width:44px;text-align:center;font-weight:bold;font-size:15px}
.step{border:1px solid #d6dae0;border-radius:10px;padding:8px 10px;margin:6px 8px;background:#fff}
.sth{font-weight:bold;font-size:14px;cursor:pointer}.sth i{display:inline-block;width:22px;height:22px;line-height:22px;border-radius:11px;background:#1f64d6;color:#fff;text-align:center;font-style:normal;margin-right:8px}
.step.open .sth{margin-bottom:8px}.step:not(.open){background:#f6f8fb}.step:not(.open) .sth i{background:#9aa6b8}.step:not(.open) .bd{display:none}
.sum{font-weight:normal;color:#1857c2;font-size:12.5px;margin-left:10px}.tip{font-size:12px;color:#5d6877;margin-bottom:6px;line-height:1.5}
.nx{margin-left:auto;border:1px solid #1f64d6;background:#fff;color:#1f64d6;border-radius:16px;padding:6px 14px;font-family:inherit;font-size:13px;font-weight:bold;cursor:pointer}
.cards{display:flex;gap:8px;flex-wrap:wrap}.card{border:1px solid #d6dae0;border-radius:8px;padding:6px 8px;cursor:pointer;background:#fafafa;width:150px;text-align:center}
.card.on{border:2px solid #e07832;background:#fff7f0}.card b{display:block;font-size:12.5px;margin-top:4px}.card span{font-size:11px;color:#5d6877;line-height:1.5;display:block}
.row{display:flex;gap:14px;align-items:flex-start}.pic{flex:0 0 auto;background:#eceef2;border-radius:8px;padding:8px}.opt{flex:1;min-width:0}
#notes{margin:6px 10px;font-size:12px;color:#5d6877;line-height:1.7}#hint{margin:6px 10px;font-size:12.5px;color:#d03a2e;font-weight:bold;min-height:16px}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:4px 12px 12px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.hubpick .rndside{display:none}
.epside:not(.rndside){display:none !important}
.card svg{display:block;margin:0 auto 4px}.zone{cursor:pointer}
.warn{display:none;margin:4px 0 8px;padding:8px 10px;border-radius:8px;background:#fdecea;border:1px solid #e9a59c;color:#a3261a;font-weight:bold}
svg text{font-family:'Malgun Gothic','Segoe UI',sans-serif}
</style></head><body>
<!--TABS-->
<div class="head">주방 키큰장<span id="size"></span></div>
<div class="step" id="st1"><div class="sth" onclick="go(1)"><i>1</i>종류<span class="sum" id="s1"></span></div><div class="bd">
  <div class="tip">앞에서 본 모습입니다. 어떤 키큰장인지 먼저 고릅니다.</div>
  <div class="warn" id="w1"></div><div class="row"><div class="pic" id="p1"></div><div class="opt"><div class="cards" id="kind"></div></div></div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(2)">다음 ▼</button></div></div></div>
<div class="step" id="st2"><div class="sth" onclick="go(2)"><i>2</i>몰딩<span class="sum" id="s2"></span></div><div class="bd">
  <div class="tip">주황색이 맨 위 몰딩 자리입니다.</div>
  <div class="warn" id="w2"></div><div class="row"><div class="pic" id="p2"></div><div class="opt" id="o2"></div></div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(3)">다음 ▼</button></div></div></div>
<div class="step" id="st3"><div class="sth" onclick="go(3)"><i>3</i>안쪽 구성<span class="sum" id="s3"></span></div><div class="bd">
  
  <div class="warn" id="w3"></div><div class="row"><div class="pic" id="p3"></div><div class="opt" id="o3"></div></div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(4)">다음 ▼</button></div></div></div>
<div class="step" id="st4"><div class="sth" onclick="go(4)"><i>4</i>문 짝수<span class="sum" id="s4"></span></div><div class="bd">
  <div class="tip">주황색이 문입니다. 가로가 넓으면 문을 더 나눕니다 (키보드 ← → 로도 바뀝니다).</div>
  <div class="warn" id="w4"></div><div class="row"><div class="pic" id="p4"></div><div class="opt" id="o4"></div></div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(5)">다음 ▼</button></div></div></div>
<div class="step" id="st5"><div class="sth" onclick="go(5)"><i>5</i>옆 마감<span class="sum" id="s5"></span></div><div class="bd">
  <div class="tip">주황색이 옆 마감입니다. 냉장고장 · 옆 키큰장 쪽은 알아서 빠집니다.</div>
  <div class="warn" id="w5"></div><div class="row"><div class="pic" id="p5"></div><div class="opt" id="o5"></div></div></div></div>
<div id="hint"></div><div id="notes"></div>
<div class="foot"><button onclick="cmd('reset')">초기화</button><button onclick="sketchup.cancel()">취소</button><button class="ok" onclick="sketchup.apply()">만들기</button></div>
<script>
var ST=null,KN={func:'기능장',bar:'홈바장',glass:'유리장'},KD={func:'밥솥 · 전자레인지 칸',bar:'홈바 칸 (플랩 · 선반)',glass:'유리문 · 우드 선반'};
function el(i){return document.getElementById(i);}
function cmd(s){try{sketchup.step(s);}catch(e){}}
function go(n){cmd('open:'+n);}
function chip(on,t,js){return '<button class="'+(on?'on':'')+'" onclick="'+js+'">'+t+'</button>';}
// 앞에서 본 그림: 부재를 뒤에서 앞 순서로 그린다. hi(부재) 가 참이면 주황색 (그 단계가 바꾸는 자리)
var COLS={body:['#fbfbf9','#9aa0a8'],back:['#f1efe9','#b9bcc2'],shelf:['#f1efe9','#9aa0a8'],door:['#e7f0fb','#1f64d6'],ep:['#e3defa','#8a72dc'],mould:['#e1dfd8','#7a8494'],kick:['#dcd9d0','#7a8494'],chan:['#c9ccd2','#7a8494'],fill:['#e1dfd8','#7a8494'],open:['#3a3f47','#22262b'],wood:['#c8a27a','#8a6a45'],frame:['#3a3f47','#22262b'],pane:['#d7ecf2','#7fb1c0'],rail:['#c9ccd2','#7a8494']};
function front(hi,W,H,nodoor,zones){var s=ST,w=s.w,h=s.h,k=Math.min((W-20)/w,(H-30)/h),ox=(W-w*k)/2,by=H-20,o='<svg width="'+W+'" height="'+H+'"><line x1="6" y1="'+by+'" x2="'+(W-6)+'" y2="'+by+'" stroke="#9aa3b0" stroke-width="1.4"/>';
  var ps=s.parts.slice().sort(function(a,b){return a[4]-b[4];});if(nodoor)ps=ps.filter(function(p){return p[0]!='door'&&p[0]!='frame'&&p[0]!='pane';});
  ps.forEach(function(p){var c=COLS[p[0]]||['#f1efe9','#9aa0a8'],on=hi&&hi(p);
    o+='<rect x="'+(ox+p[1]*k).toFixed(1)+'" y="'+(by-p[6]*k).toFixed(1)+'" width="'+Math.max((p[2]-p[1])*k,0.8).toFixed(1)+'" height="'+Math.max((p[6]-p[5])*k,0.8).toFixed(1)+'" fill="'+(on?'#f8c9a0':c[0])+'" stroke="'+(on?'#e07832':c[1])+'" stroke-width="'+(on?1.6:0.8)+'"/>';});
  (zones||[]).forEach(function(z){var on=z[0]==Z3;o+='<rect class="zone" onclick="pickz(\''+z[0]+'\')" x="'+(ox+z[1]*k).toFixed(1)+'" y="'+(by-z[4]*k).toFixed(1)+'" width="'+((z[2]-z[1])*k).toFixed(1)+'" height="'+((z[4]-z[3])*k).toFixed(1)+'" fill="'+(on?'#f0a04b':'#ffffff')+'" fill-opacity="'+(on?0.38:0.01)+'" stroke="'+(on?'#e07832':'#8a96a8')+'" stroke-width="'+(on?2.4:1)+'" stroke-dasharray="'+(on?'':'5 4')+'"/><text x="'+(ox+(z[1]+z[2])/2*k).toFixed(1)+'" y="'+(by-(z[3]+z[4])/2*k+4).toFixed(1)+'" font-size="11" font-weight="bold" fill="'+(on?'#8a3d08':'#4a5564')+'" text-anchor="middle" style="pointer-events:none">'+z[5]+'</text>';});
  o+='<text x="'+(W/2)+'" y="'+(H-5)+'" font-size="10.5" fill="#7a8494" text-anchor="middle">'+Math.round(w)+' × '+Math.round(h)+'</text></svg>';return o;}
var Z3='low';function pickz(z){Z3=z;render();}
// 고르는 카드의 작은 그림들
function ic(inner){return '<svg viewBox="0 0 90 70" width="90" height="70">'+inner+'</svg>';}
var BX='<rect x="20" y="6" width="50" height="58" fill="#fbfbf9" stroke="#7a8494"/>';
function icLow(q){if(q=='door')return ic(BX+'<rect x="22" y="8" width="22" height="54" fill="#e7f0fb" stroke="#1f64d6"/><rect x="46" y="8" width="22" height="54" fill="#e7f0fb" stroke="#1f64d6"/>');
  if(q=='d2')return ic(BX+'<rect x="22" y="8" width="46" height="26" fill="#e7f0fb" stroke="#1f64d6"/><rect x="22" y="36" width="46" height="26" fill="#e7f0fb" stroke="#1f64d6"/>');
  if(q=='d3')return ic(BX+'<rect x="22" y="8" width="46" height="17" fill="#e7f0fb" stroke="#1f64d6"/><rect x="22" y="27" width="46" height="17" fill="#e7f0fb" stroke="#1f64d6"/><rect x="22" y="46" width="46" height="16" fill="#e7f0fb" stroke="#1f64d6"/>');
  if(q=='robo')return ic(BX+'<rect x="22" y="8" width="46" height="30" fill="#e7f0fb" stroke="#1f64d6"/><rect x="22" y="40" width="46" height="22" fill="#3a3f47"/><rect x="34" y="44" width="22" height="14" rx="3" fill="#f4f4f2"/><ellipse cx="45" cy="60" rx="12" ry="2.5" fill="#d9dde3"/>');
  return ic(BX);}
function icBin(q){var w='<rect x="20" y="6" width="50" height="58" fill="#c8a27a" stroke="#8a6a45"/>';
  return ic(w+(q=='flap'?'<rect x="24" y="10" width="42" height="16" fill="#a37a58" stroke="#5d4630"/><text x="45" y="22" font-size="8" fill="#fff" text-anchor="middle">위로 열림</text>':'<line x1="20" y1="30" x2="70" y2="30" stroke="#5d4630" stroke-width="3"/>'));}
function icSide(q){var o='<rect x="20" y="6" width="50" height="58" fill="#c8a27a" stroke="#8a6a45"/>';
  if(q=='l')o+='<rect x="12" y="6" width="9" height="58" fill="#f8c9a0" stroke="#e07832" stroke-dasharray="3 2"/><text x="45" y="39" font-size="9" fill="#5d4630" text-anchor="middle">← 트임</text>';
  if(q=='r')o+='<rect x="69" y="6" width="9" height="58" fill="#f8c9a0" stroke="#e07832" stroke-dasharray="3 2"/><text x="45" y="39" font-size="9" fill="#5d4630" text-anchor="middle">트임 →</text>';
  if(q=='none')o+='<text x="45" y="39" font-size="9" fill="#5d4630" text-anchor="middle">양옆 막힘</text>';return ic(o);}
// EP 자리: 위에서 본 장의 한쪽 끝 (아래쪽이 문)
function icEp(k){var E='fill="#e3defa" stroke="#8a72dc"',D='fill="#e7f0fb" stroke="#1f64d6"',o='<rect x="'+(k=='sur'?34:30)+'" y="10" width="'+(k=='sur'?42:46)+'" height="40" fill="#fbfbf9" stroke="#7a8494"/><text x="55" y="33" font-size="9" fill="#7a8494" text-anchor="middle">통</text>';
  if(k=='back')o+='<rect x="20" y="10" width="10" height="40" '+E+'/><rect x="20" y="50" width="56" height="7" '+D+'/>';
  if(k=='front')o+='<rect x="20" y="10" width="10" height="47" '+E+'/><rect x="30" y="50" width="46" height="7" '+D+'/>';
  if(k=='sur')o+='<rect x="14" y="50" width="20" height="7" fill="#f8c9a0" stroke="#e07832"/><rect x="36" y="50" width="40" height="7" '+D+'/><line x1="14" y1="6" x2="14" y2="60" stroke="#5d6877" stroke-width="2"/>';
  if(k=='round')o+='<path d="M12 10 L30 10 L30 57 L24 57 A12 12 0 0 1 12 45 Z" '+E+'/><rect x="32" y="50" width="44" height="7" '+D+'/>';
  return ic(o+'<text x="52" y="67" font-size="8" fill="#1f64d6" text-anchor="middle">문 (앞)</text>');}
// 몰딩: 옆에서 본 맨 윗부분 (왼쪽이 벽 · 위가 천장 · 오른쪽이 문)
function icMd(k){var o='<line x1="8" y1="6" x2="84" y2="6" stroke="#5d6877" stroke-width="2"/><line x1="10" y1="6" x2="10" y2="66" stroke="#5d6877" stroke-width="2"/>';
  if(k=='in')o+='<rect x="12" y="20" width="56" height="46" fill="#fbfbf9" stroke="#7a8494"/><rect x="60" y="7" width="8" height="13" fill="#f8c9a0" stroke="#e07832"/><rect x="69" y="15" width="8" height="51" fill="#e7f0fb" stroke="#1f64d6"/>';
  else o+='<rect x="12" y="8" width="56" height="58" fill="#fbfbf9" stroke="#7a8494"/><rect x="69" y="8" width="8" height="58" fill="#e7f0fb" stroke="#1f64d6"/>';
  return ic(o);}
function card(on,pic,t,d,js){return '<div class="card'+(on?' on':'')+'" style="width:118px" onclick="'+js+'">'+pic+'<b>'+t+'</b>'+(d?'<span>'+d+'</span>':'')+'</div>';}
// 종류 카드의 작은 그림 (정해진 모양)
function kpic(kd){var o='<svg viewBox="0 0 130 150" width="130" height="150"><rect x="38" y="6" width="54" height="136" fill="#fbfbf9" stroke="#7a8494"/>';
  if(kd=='func')o+='<rect x="40" y="8" width="50" height="28" fill="#e7f0fb" stroke="#1f64d6"/><rect x="42" y="40" width="46" height="24" fill="#3a3f47"/><rect x="42" y="68" width="46" height="24" fill="#3a3f47"/><rect x="50" y="74" width="30" height="14" rx="5" fill="#f4f4f2"/><rect x="40" y="96" width="50" height="42" fill="#e7f0fb" stroke="#1f64d6"/>';
  else if(kd=='bar')o+='<rect x="40" y="8" width="50" height="34" fill="#e7f0fb" stroke="#1f64d6"/><rect x="42" y="46" width="46" height="40" fill="#c8a27a" stroke="#8a6a45"/><line x1="42" y1="66" x2="88" y2="66" stroke="#8a6a45"/><rect x="40" y="90" width="50" height="48" fill="#e7f0fb" stroke="#1f64d6"/>';
  else{o+='<rect x="40" y="8" width="50" height="130" fill="#d7ecf2" stroke="#3a3f47" stroke-width="2.4"/>';for(var i=1;i<5;i++)o+='<line x1="42" y1="'+(8+26*i)+'" x2="88" y2="'+(8+26*i)+'" stroke="#8a6a45" stroke-width="1.6"/>';}
  return o+'<line x1="20" y1="142" x2="110" y2="142" stroke="#9aa3b0"/></svg>';}
function render(){if(!ST)return;var s=ST,PW=230,PH=340;
  el('size').textContent=(KN[s.kind]||'')+' · 박스 '+Math.round(s.w)+' × '+Math.round(s.h)+' × '+Math.round(s.d);
  for(var i=1;i<=5;i++)el('st'+i).className='step'+(s.open==i?' open':'');
  var isDoor=function(p){return p[0]=='door'||p[0]=='frame'||p[0]=='pane';};
  // ① 종류
  el('p1').innerHTML=front(null,PW,PH);
  el('kind').innerHTML=['func','bar','glass'].map(function(q){return '<div class="card'+(s.kind==q?' on':'')+'" onclick="cmd(\'kind:'+q+'\')">'+kpic(q)+'<b>'+KN[q]+'</b><span>'+KD[q]+'</span></div>';}).join('');
  el('s1').textContent=KN[s.kind]||'';
  // ② 안쪽 구성
  var inf=s.info||{},h2='',sm2='';
  if(s.kind=='glass'){var gn=inf.gsh||0;
    el('p3').innerHTML=front(function(p){return (p[0]=='shelf'||p[0]=='wood')&&(p[6]-p[5])<40;},PW,PH,true);
    h2+='<div class="line"><b>선반</b><div class="chips"><button onclick="cmd(\'gsh:'+Math.max(1,gn-1)+'\')">−</button><span class="num">'+gn+'단</span><button onclick="cmd(\'gsh:'+Math.min(8,gn+1)+'\')">+</button>'+chip(!s.gsh,'자동',"cmd('gsh:0')")+'</div></div><div class="tip">자동: 높이에 맞춰 알아서 나눕니다. 그림은 문을 떼고 본 안쪽입니다.</div>';sm2='선반 '+gn+'단';}
  else{var mid=s.kind=='bar'?inf.bar:inf.rice,zl=mid?mid[0]:s.h*0.4,fx=inf.fit||[0,s.w],zs=[['low',fx[0],fx[1],0,zl-30,'아래 칸']];
    if(s.kind=='bar'&&inf.bar){zs.push(['bar',fx[0],fx[1],inf.bar[0],inf.bar[1],'홈바 안쪽']);}
    if(s.kind!='bar'&&Z3!='low')Z3='low';
    el('p3').innerHTML=front(null,PW,PH,false,zs);
    h2+='<div class="tip">그림에서 바꿀 자리를 누르세요 (주황색 = 지금 고르는 자리)</div><div class="chips" style="margin-bottom:8px">'+zs.map(function(z){return chip(Z3==z[0],z[5],"pickz('"+z[0]+"')");}).join('')+'</div>';
    if(Z3=='low'){h2+='<div class="cards">';for(var q in s.lows)h2+=card(s.low==q,icLow(q),s.lows[q],'',"cmd('low:"+q+"')");h2+='</div>';
      if(s.low=='robo'){h2+='<div class="tip" style="margin-top:6px">넣을 로봇청소기 (다빈 가전의 제품)</div><div class="chips" style="margin-bottom:8px">'+chip(s.robo=='none','자리만',"cmd('robo:none')")+(s.robos||[]).map(function(r){return chip(s.robo==r.id,r.name,"cmd('robo:"+r.id+"')");}).join('')+'</div>';}}
    else{h2+='<div class="tip"><b>홈바 안쪽</b></div><div class="cards">'+card(s.bin=='flap',icBin('flap'),'플랩장','위에 위로 여는 작은 장',"cmd('bin:flap')")+card(s.bin=='shelf',icBin('shelf'),'선반','우드 선반 한 장',"cmd('bin:shelf')")+'</div>';
      h2+='<div class="tip" style="margin-top:8px"><b>옆 트임</b> (홈바 칸의 옆을 틔워 옆에서도 보이게)</div><div class="cards">'+card(s.bside=='none',icSide('none'),'없음','',"cmd('bside:none')")+card(s.bside=='l',icSide('l'),'왼쪽','',"cmd('bside:l')")+card(s.bside=='r',icSide('r'),'오른쪽','',"cmd('bside:r')")+'</div>';}
    sm2='아래 '+(s.lows[s.low]||'')+(s.kind=='bar'?' · '+(s.bin=='flap'?'플랩장':'선반')+(s.bside=='none'?'':' · '+(s.bside=='l'?'왼쪽':'오른쪽')+' 트임'):'');}
  el('o3').innerHTML=h2;el('s3').textContent=sm2;
  // ③ 문 짝수
  var dd=s.doors||[1,0];
  el('p4').innerHTML=front(isDoor,PW,PH);
  el('o4').innerHTML='<div class="line"><b>문 짝수</b><div class="chips"><button onclick="cmd(\'dn:-1\')">−</button><span class="num">'+dd[0]+'짝</span><button onclick="cmd(\'dn:1\')">+</button>'+chip(!s.dn,'자동',"cmd('dn:auto')")+'</div></div><div class="tip">한 짝 폭 '+dd[1]+'</div>';
  el('s4').textContent=dd[0]+'짝 · 한 짝 '+dd[1];
  // ④ 몰딩
  el('p2').innerHTML=front(function(p){return p[0]=='mould'||(s.mould!='in'&&p[6]>=s.h-3&&p[5]>=s.h-25);},PW,PH);
  el('o2').innerHTML='<div class="tip">옆에서 본 맨 윗부분 (왼쪽이 벽 · 위가 천장 · 오른쪽이 문)</div><div class="cards">'+card(s.mould=='in',icMd('in'),'속몰딩','높이 30 · 문 위로 20 보임 (상부장과 같음)',"cmd('mould:in')")+card(s.mould!='in',icMd('none'),'무몰딩','문이 맨 위까지',"cmd('mould:none')")+'</div>';
  el('s2').textContent=s.mould=='in'?'속몰딩':'무몰딩';
  // ⑤ 옆 마감
  el('p5').innerHTML=front(function(p){return p[0]=='ep'||(p[0]=='mould'&&(p[2]-p[1])<=61&&(p[6]-p[5])>300);},PW,PH);
  el('o5').innerHTML='<div class="line"><b>왼쪽</b><div class="chips">'+chip(s.ep_l,'있음',"cmd('ep:l:1')")+chip(!s.ep_l,'없음',"cmd('ep:l:0')")+'</div></div><div class="line"><b>오른쪽</b><div class="chips">'+chip(s.ep_r,'있음',"cmd('ep:r:1')")+chip(!s.ep_r,'없음',"cmd('ep:r:0')")+'</div></div>';
  var FN={front:'EP · 문 앞',back:'EP · 문 뒤',sur:'서라운딩',round:'라운드'};
  el('o5').innerHTML+='<div class="tip" style="margin-top:8px"><b>마감 종류</b> (위에서 본 끝 모습 · 아래쪽이 문)</div><div class="cards">'+card(s.fin=='front',icEp('front'),'EP · 문 앞','EP 가 문 면까지 나옴',"cmd('fin:front')")+card(s.fin=='back',icEp('back'),'EP · 문 뒤','문이 EP 앞날을 덮음',"cmd('fin:back')")+card(s.fin=='sur',icEp('sur'),'서라운딩','문 면에 폭 60 테 (벽 사이에 넣을 때)',"cmd('fin:sur')")+card(s.fin=='round',icEp('round'),'라운드','끝 모서리를 둥글게',"cmd('fin:round')")+'</div>'+(s.fin=='round'?'<div class="line" style="margin-top:6px"><b>반지름</b><div class="chips">'+(s.rads||[]).map(function(r){return chip(s.rad==r,'R'+r,"cmd('rad:"+r+"')");}).join('')+'</div></div>':'')+'<div class="tip">EP 문 앞·뒤와 라운드는 다른 가구에도 같이 적용됩니다.</div>';
  el('s5').textContent='왼쪽 '+(s.ep_l?'있음':'없음')+' · 오른쪽 '+(s.ep_r?'있음':'없음')+' · '+(FN[s.fin]||'');
  for(var wi=1;wi<=5;wi++){var we=el('w'+wi);we.textContent=(s.open==wi&&s.error)?('⚠ '+s.error):'';we.style.display=(s.open==wi&&s.error)?'block':'none';}
  el('hint').textContent=(s.error&&!(s.open>=1&&s.open<=5))?s.error:'';
  el('notes').innerHTML=(s.notes||[]).map(function(n){return '· '+n;}).join('<br>');}
function setS(s){ST=s;try{render();}catch(e){try{sketchup.jslog('render: '+e.message);}catch(x){}el('hint').textContent='화면 오류: '+e.message;}}
document.addEventListener('keydown',function(e){
  if(e.key==' '||e.code=='Space'){e.preventDefault();try{sketchup.space();}catch(x){}}
  if(e.key=='ArrowLeft'){cmd('dn:-1');} if(e.key=='ArrowRight'){cmd('dn:1');}});
/*STATE*/
</script></body></html>
      HTML
    end
  end
end

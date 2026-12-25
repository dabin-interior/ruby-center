# encoding: UTF-8
# 다빈 가전 - 시스템에어컨: 고르는 화면은 여기(가전)에 있고,
# 만드는 일과 천장 타공(구멍이 따라 움직이는 것 포함)은 다빈 조명 루비의 것을 그대로 쓴다.
require 'sketchup.rb'
require 'json'

module DabinAppliance
  # 설정창 맨 위의 종류 버튼 (냉장고 · 인덕션 · 시스템에어컨 · 로봇청소기)
  remove_const(:KINDS) if const_defined?(:KINDS, false)
  KINDS = [%w[fridge 냉장고], %w[cook 인덕션], %w[air 시스템에어컨], %w[robot 로봇청소기], %w[tv 벽걸이TV], %w[dish 식기세척기]].freeze

  def self.kind_bar(cur)
    '<div class="kind">' + KINDS.map { |k, nm| %(<button class="#{k == cur ? 'on' : ''}" onclick="#{k == cur ? '' : "sketchup.kind('#{k}')"}">#{nm}</button>) }.join + '</div>'
  end

  def self.open_kind(k)
    case k.to_s
    when 'cook' then Cook.start
    when 'air' then Air.start
    when 'robot' then Robo.start
    when 'tv' then Tv.start
    when 'dish' then Dish.start
    else start
    end
  end

  module Air
    def self.ready?
      defined?(::DabinLight) && ::DabinLight.respond_to?(:ac_specs) && defined?(::DabinLight::LightTool)
    end

    def self.icon_data
      pth = File.join(File.dirname(__FILE__), 'icon.png')
      return '' unless File.exist?(pth)
      'data:image/png;base64,' + [File.binread(pth)].pack('m0')
    end

    def self.html
      specs = ready? ? ::DabinLight.ac_specs : {}
      cur = ready? ? ::DabinLight.ac_model : ''
      rot = ready? ? ::DabinLight.ac_rot : 0
      rows = specs.map { |k, v| { id: k, name: v[:name], short: v[:short], w: v[:w], d: v[:d], t: v[:t], bw: v[:bw], bd: v[:bd], bh: v[:bh], brand: v[:brand] } }.to_json
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;display:flex;flex-direction:column}
.head{display:flex;align-items:center;gap:10px;padding:10px 16px;background:#fff;border-bottom:1px solid #dde2ea}
.head img{width:28px;height:28px}
.head b{font-size:15px}
.head span{font-size:12px;color:#7a8494;margin-left:auto}
.kind{display:flex;background:#e3e7ee;border-radius:9px;padding:3px;gap:3px;margin-left:8px}
.kind button{border:0;background:transparent;border-radius:7px;padding:6px 14px;font-size:13px;font-family:inherit;color:#4a5564;cursor:pointer;white-space:nowrap}
.kind button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.wrap{flex:1;display:flex;gap:14px;padding:12px 16px 0;min-height:0}
.left{width:320px;display:flex;flex-direction:column;min-height:0}
.right{flex:1;display:flex;flex-direction:column;min-height:0;overflow-y:auto}
.seg{display:flex;background:#e3e7ee;border-radius:8px;padding:3px;gap:3px}
.seg button{flex:1;border:0;background:transparent;border-radius:6px;padding:5px 0;font-size:12px;font-family:inherit;color:#4a5564;cursor:pointer}
.seg button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.grid{flex:1;overflow-y:auto;display:grid;grid-template-columns:1fr;gap:8px;align-content:start;padding:8px 4px 8px 2px}
.card{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:8px 6px 7px;cursor:pointer;text-align:center}
.card:hover{border-color:#1f64d6}
.card.on{border:2px solid #1f64d6;background:#eef4ff}
.card svg{display:block;margin:0 auto}
.card b{display:block;font-size:12.5px;margin-top:4px}
.card span{display:block;font-size:11px;color:#7a8494}
.view{background:#fff;border:1px solid #dde2ea;border-radius:12px;text-align:center;padding-bottom:6px}
.cap{font-size:12px;color:#7a8494;margin:7px 0 0}
#guide{font-size:12.5px;color:#4a5564;line-height:1.65;padding:6px 14px 4px;text-align:left}
.edit{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:10px 12px 4px;margin-top:9px}
.erow{display:flex;align-items:center;gap:8px;margin-bottom:8px;font-size:13px}
.erow>span{width:62px;flex:none;font-size:12px;color:#5d6877;font-weight:bold}
.none{padding:30px 20px;font-size:14px;color:#b5531a;line-height:1.7}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:10px 16px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.foot button.ok:disabled{background:#aab7cf;border-color:#aab7cf;cursor:default}
</style></head><body>
<div class="head"><img src="#{icon_data}"><b>가전</b>#{DabinAppliance.kind_bar('air')}<span>에어컨 고르기 → 확인 → 천장 클릭</span></div>
<div class="wrap">
  <div class="left">
    <div class="seg" id="brand"></div>
    <div class="grid" id="grid"></div>
  </div>
  <div class="right">
    <div class="view">
      <div class="cap">아래에서 올려다본 모양 (빨간 점선 = 천장 타공, 천장 속 본체 크기)</div>
      <svg id="plan" width="470" height="230" viewBox="0 0 470 230"></svg>
      <div class="cap">옆에서 본 모양 (천장 속 본체 + 천장 아래 판넬)</div>
      <svg id="sec" width="470" height="150" viewBox="0 0 470 150"></svg>
      <div id="guide"></div>
    </div>
    <div class="edit">
      <div class="erow"><span>놓는 방향</span><div class="seg" id="rot" style="flex:1"></div></div>
    </div>
  </div>
</div>
<div class="foot"><button onclick="sketchup.cancel()">닫기</button><button class="ok" id="okb" onclick="ok()">확인</button></div>
<script>
var ROWS=#{rows},sel='#{cur}',rot=#{rot.to_i},brand='lg';
function el(i){return document.getElementById(i);}
function cur(){for(var i=0;i<ROWS.length;i++)if(ROWS[i].id==sel)return ROWS[i];return ROWS[0];}
// 판넬을 아래에서 본 그림: 바람 나오는 긴 틈 + 흡입 그릴
function panel(a,k,px,py,dash){var lg=a.brand=='lg',hw=a.w/2*k,hd=a.d/2*k,R=(lg?12:20)*k,line='#4a5564',p='';
  var v1=-a.d/2+(lg?0.23:0.21)*a.d,g0=-a.d/2+(lg?0.60:0.33)*a.d;
  p+='<rect x="'+(px-hw)+'" y="'+(py-hd)+'" width="'+(hw*2)+'" height="'+(hd*2)+'" rx="'+R+'" fill="#f6f7f9" stroke="'+line+'" stroke-width="1.3"/>';
  p+='<rect x="'+(px-hw+R)+'" y="'+(py+hd+(-a.d/2-v1)*k+1)+'" width="'+(hw*2-R*2)+'" height="'+Math.max(2,(v1+a.d/2)*k-R*0.6)+'" rx="2" fill="#dfe2e6" stroke="'+line+'" stroke-width="0.8"/>';
  var gy=py-hd+R*0.5,gh=(a.d/2-g0)*k-R*0.8;
  p+='<rect x="'+(px-hw+R)+'" y="'+gy+'" width="'+(hw*2-R*2)+'" height="'+gh+'" rx="'+(lg?2:R*0.8)+'" fill="'+(lg?'#e9ebee':'#f6f7f9')+'" stroke="'+line+'" stroke-width="0.8"/>';
  var n=lg?9:6,gx0=px-hw+R+(lg?4*k:hw*0.22),gx1=px+hw-R-(lg?4*k:hw*0.22);
  for(var i=1;i<n;i++){var yy=gy+(lg?3*k:gh*0.32)+(gh-(lg?6*k:gh*0.42))*i/n;p+='<line x1="'+gx0+'" y1="'+yy+'" x2="'+gx1+'" y2="'+yy+'" stroke="#9aa3b0" stroke-width="0.7"/>';}
  if(dash)p+='<rect x="'+(px-a.bw/2*k)+'" y="'+(py-a.bd/2*k)+'" width="'+(a.bw*k)+'" height="'+(a.bd*k)+'" fill="none" stroke="#e0563f" stroke-width="1.5" stroke-dasharray="7 4"/>';
  return p;}
function grid(){var b='';[['lg','LG 휘센'],['ss','삼성 무풍']].forEach(function(n){b+='<button class="'+(n[0]==brand?'on':'')+'" data-k="'+n[0]+'">'+n[1]+'</button>';});el('brand').innerHTML=b;
  Array.prototype.forEach.call(el('brand').children,function(x){x.onclick=function(){brand=x.getAttribute('data-k');var f=ROWS.filter(function(r){return r.brand==brand;});if(f.length)sel=f[0].id;render();};});
  var h='';ROWS.filter(function(r){return r.brand==brand;}).forEach(function(r){
    h+='<div class="card'+(r.id==sel?' on':'')+'" data-id="'+r.id+'"><svg width="290" height="112" viewBox="0 0 290 112">'+panel(r,0.18,145,56,false)+'</svg><b>'+r.name+'</b><span>판넬 '+r.w+' × '+r.d+' · 천장 속 본체 '+r.bw+' × '+r.bd+' × '+r.bh+'</span></div>';});
  el('grid').innerHTML=h;Array.prototype.forEach.call(el('grid').children,function(c){c.onclick=function(){sel=c.getAttribute('data-id');render();};});}
function render(){if(!ROWS.length){el('grid').innerHTML='<div class="none">시스템에어컨은 소스넣기 루비의 만들기·천장 타공 기능을 같이 씁니다.<br>소스넣기 루비가 켜져 있어야 넣을 수 있습니다.</div>';el('okb').disabled=true;return;}
  var a=cur();brand=a.brand;grid();
  var k=Math.min(400/a.w,150/a.d),px=235,py=104,red='#e0563f',blu='#1f64d6',o='';
  o+='<rect x="0" y="0" width="470" height="230" fill="#e6e9ee"/>'+panel(a,k,px,py,true);
  o+='<line x1="'+(px-a.w/2*k)+'" y1="'+(py+a.d/2*k+14)+'" x2="'+(px+a.w/2*k)+'" y2="'+(py+a.d/2*k+14)+'" stroke="'+blu+'" stroke-width="1.2"/><text x="'+px+'" y="'+(py+a.d/2*k+30)+'" font-size="12" font-weight="bold" fill="'+blu+'" text-anchor="middle">판넬 '+a.w+' × '+a.d+'</text>';
  o+='<text x="'+px+'" y="'+(py-a.d/2*k-8)+'" font-size="12" font-weight="bold" fill="'+red+'" text-anchor="middle">천장 타공 '+a.bw+' × '+a.bd+'</text>';
  el('plan').innerHTML=o;
  var s='',sk=Math.min(400/a.w,0.5),cy=92;
  s+='<rect x="0" y="0" width="470" height="'+cy+'" fill="#dfe3e9"/><rect x="0" y="'+cy+'" width="470" height="'+(150-cy)+'" fill="#f4f5f7"/><line x1="0" y1="'+cy+'" x2="470" y2="'+cy+'" stroke="#8f98a6" stroke-width="1.5"/>';
  s+='<rect x="'+(px-a.bw/2*sk)+'" y="'+(cy-a.bh*sk*1.5)+'" width="'+(a.bw*sk)+'" height="'+(a.bh*sk*1.5)+'" fill="#c3c8ce" stroke="#8f98a6" stroke-width="1.2"/>';
  s+='<rect x="'+(px-a.w/2*sk)+'" y="'+cy+'" width="'+(a.w*sk)+'" height="'+Math.max(a.t*sk*1.5,7)+'" rx="3" fill="#f6f7f9" stroke="#4a5564" stroke-width="1.3"/>';
  s+='<text x="12" y="'+(cy-8)+'" font-size="11" fill="#7a8494">천장 속</text><text x="12" y="'+(cy+16)+'" font-size="11" fill="#7a8494">실내</text>';
  s+='<text x="'+px+'" y="'+(cy+38)+'" font-size="12" font-weight="bold" fill="#4a5564" text-anchor="middle">천장 아래로 '+a.t+' · 천장 속으로 '+a.bh+'</text>';
  el('sec').innerHTML=s;
  el('guide').innerHTML='<b style="color:'+blu+'">'+a.name+'</b> · 판넬 '+a.w+' × '+a.d+', 천장 아래로 '+a.t+'<br><b style="color:'+red+'">천장 타공 '+a.bw+' × '+a.bd+'</b> (천장 속 본체 크기, 높이 '+a.bh+')<br>넣을 때: 천장을 클릭하면 타공이 뚫리고 에어컨이 들어갑니다. Tab = 90도씩 돌리기. 옮기면 타공도 따라갑니다.<br><span style="color:#8a93a1">만들기와 천장 타공은 소스넣기 루비의 기능을 그대로 씁니다 (전과 같은 모형).</span>';
  var r='';[[0,'가로'],[90,'세로']].forEach(function(it){r+='<button data-k="'+it[0]+'" class="'+((rot%180)==it[0]?'on':'')+'">'+it[1]+'</button>';});el('rot').innerHTML=r;
  Array.prototype.forEach.call(el('rot').children,function(x){x.onclick=function(){rot=parseInt(x.getAttribute('data-k'),10);render();};});}
function ok(){if(!ROWS.length)return;sketchup.apply(sel,rot);}
render();
</script></body></html>
      HTML
    end

    def self.show
      @dlg.close if @dlg && @dlg.visible?
      @dlg = UI::HtmlDialog.new(dialog_title: '가전', preferences_key: 'DabinApplianceAir1',
                                width: 860, height: 800, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
      dlg = @dlg
      dlg.add_action_callback('apply') do |_ctx, key, rot|
        if Air.ready?
          ld = ::DabinLight::DICT
          Sketchup.write_default(ld, 'kind', 'ac')
          Sketchup.write_default(ld, 'ac_model', key.to_s) if ::DabinLight.ac_specs.key?(key.to_s)
          Sketchup.write_default(ld, 'ac_rot', [0, 90, 180, 270].include?(rot.to_i) ? rot.to_i : 0)
          Sketchup.focus if Sketchup.respond_to?(:focus)          # 확인을 눌러도 창은 닫지 않는다 (넣을 때마다 다시 열지 않게)
          Sketchup.active_model.select_tool(::DabinLight::LightTool.new)
        else
          UI.messagebox('소스넣기 루비가 켜져 있어야 시스템에어컨을 넣을 수 있습니다.')
        end
      end
      dlg.add_action_callback('kind') { |_ctx, k| dlg.close; DabinAppliance.open_kind(k) }
      dlg.add_action_callback('cancel') { |_ctx| dlg.close }
      dlg.set_html(html)
      dlg.center
      dlg.show
    end

    def self.start
      show
    rescue StandardError => e
      DabinAppliance.log("에어컨 설정창 오류: #{e.class}: #{e.message}")
      UI.messagebox("설정창을 열지 못했습니다.\n#{e.message}")
    end
  end
end

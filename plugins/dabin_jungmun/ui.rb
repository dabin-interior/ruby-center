# encoding: UTF-8
# 다빈 중문: 옵션창, 넣기 도구, 열기/닫기 도구, 툴바
require 'json'

module DabinJungmun
  # 옵션 기본값
  def self.defaults
    {
    'type' => 'slide3',
    'bar' => true, 'bar_h' => 900,
    'glass_top' => '투명', 'glass_bottom' => '모루',
    'muntin' => 'none', 'muntin_v' => 2, 'muntin_h' => 2, 'muntin_zone' => 'top',
    'handle' => 'pocket', 'mold' => true, 'mold_t' => 40, 'sw' => 25,
    'swing_layout' => 'single', 'slide_count' => 1, 'slide_mount' => 'ceiling'
    }
  end

  # 옵션은 스케치업이 켜져 있는 동안만 기억한다. 껐다 켜면 기본값으로 돌아간다
  def self.opts
    @opts ||= {}
    h = {}
    defaults.each do |k, dv|
      v = @opts.key?(k) ? @opts[k] : dv
      h[k] = case dv
             when true, false then (v == true || v.to_s == 'true')
             when Integer then v.to_i
             else v.to_s
             end
    end
    h['glass_top'] = '투명' unless GLASS_TYPES.include?(h['glass_top'])
    h['glass_bottom'] = '모루' unless (GLASS_TYPES + ['패널']).include?(h['glass_bottom'])
    h['muntin'] = 'none' unless %w[none v h grid].include?(h['muntin'])
    h['muntin_zone'] = 'top' unless %w[top all].include?(h['muntin_zone'])
    h['handle'] = 'pocket' unless %w[pocket bar none].include?(h['handle'])
    h['type'] = 'slide3' unless %w[slide3 swing slide].include?(h['type'])
    h['swing_layout'] = 'single' unless %w[single double asym].include?(h['swing_layout'])
    h['slide_count'] = 1 unless [1, 2].include?(h['slide_count'])
    h['slide_mount'] = 'ceiling' unless %w[ceiling recess wall].include?(h['slide_mount'])
    h
  end

  def self.save_opts(h)
    @opts ||= {}
    defaults.each_key do |k|
      @opts[k] = h[k] if h.key?(k)
    end
  end

  # ---------------------------------------------------------------
  # 옵션창
  # ---------------------------------------------------------------
  module Panel
    def self.html
      o = DabinJungmun.opts
      tops = GLASS_TYPES.map { |g| "<option>#{g}</option>" }.join
      bots = (GLASS_TYPES + ['패널']).map { |g| "<option value=\"#{g}\">#{g == '패널' ? '통판 (불투명)' : g}</option>" }.join
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
body{margin:0;padding:12px;font-family:'Malgun Gothic',sans-serif;font-size:13px;background:#f4f4f4;color:#222;user-select:none}
h3{margin:12px 0 6px;font-size:13px;color:#1a73e8;border-bottom:1px solid #d6d6d6;padding-bottom:3px}
h3:first-child{margin-top:0}
.row{display:flex;align-items:center;margin:5px 0;gap:6px;white-space:nowrap}
.row>label.t{width:78px;flex:none}
select,input[type=number]{font-size:13px;padding:2px 4px}
select{flex:1;min-width:0}
input[type=number]{width:62px}
.dim{opacity:.45}
button{width:100%;margin-top:12px;padding:8px;font-size:14px;font-weight:bold;color:#fff;background:#1a73e8;border:0;border-radius:6px;cursor:pointer}
button:hover{background:#155fc0}
.tip{font-size:11.5px;color:#666;margin-top:8px;line-height:1.5}
.wrap{display:flex;gap:14px;align-items:flex-start}
.form{width:296px;flex:none}
.pv{flex:1;min-width:200px;position:sticky;top:0;text-align:center}
.pv svg{width:100%;height:auto;max-height:520px;background:#fff;border:1px solid #d6d6d6;border-radius:6px}
.pvt{font-size:11.5px;color:#666;margin-top:6px}
</style></head><body><div class="wrap"><div class="form">
<h3>종류</h3>
<div class="row"><label class="t">중문 종류</label><select id="type">
<option value="slide3">3연동 슬라이딩</option>
<option value="swing">스윙 (여닫이)</option><option value="slide">슬라이딩 (벽면 레일)</option></select></div>
<div class="row" id="swing_row"><label class="t">개폐 형태</label><select id="swing_layout">
<option value="single">편개형 (외짝)</option><option value="double">양개형 (대칭)</option><option value="asym">양개형 (비대칭)</option></select></div>
<div class="row" id="slide_row"><label class="t">개폐 형태</label><select id="slide_count">
<option value="1">편개형 (1짝)</option><option value="2">양개형 (2짝, 양쪽으로 열림)</option></select></div>
<div class="row" id="mount_row"><label class="t">레일 위치</label><select id="slide_mount">
<option value="ceiling">천장에 부착</option><option value="recess">천장 매립</option><option value="wall">개구부 위 벽면</option></select></div>
<h3>유리</h3>
<div class="row"><label><input type="checkbox" id="bar"> 하부 가로바</label><span id="barh_wrap">&nbsp;바닥에서 <input type="number" id="bar_h" step="10" min="300" max="1800"> mm</span></div>
<div class="row"><label class="t">위 유리</label><select id="glass_top">#{tops}</select></div>
<div class="row" id="bot_row"><label class="t">아래 유리</label><select id="glass_bottom">#{bots}</select></div>
<h3>간살</h3>
<div class="row"><label class="t">간살</label><select id="muntin">
<option value="none">없음</option><option value="v">세로</option><option value="h">가로</option><option value="grid">격자</option></select></div>
<div class="row" id="mun_row"><label class="t">줄 수</label>세로 <input type="number" id="muntin_v" min="1" max="60" style="width:46px"> 가로 <input type="number" id="muntin_h" min="1" max="60" style="width:46px"></div>
<div class="row" id="zone_row"><label class="t">간살 위치</label><select id="muntin_zone">
<option value="top">위 칸만</option><option value="all">위·아래 모두</option></select></div>
<h3>마감</h3>
<div class="row"><label class="t">손잡이</label><select id="handle">
<option value="pocket">포켓형 (매립)</option><option value="bar">세로 바</option><option value="none">없음</option></select></div>
<div class="row"><label class="t">문짝 틀 폭</label><input type="number" id="sw" min="15" max="60"> mm</div>
<div class="row"><label><input type="checkbox" id="mold"> 테두리 몰딩</label><span id="moldt_wrap">&nbsp;두께 <input type="number" id="mold_t" min="10" max="120" step="5"> mm</span></div>
<button onclick="send(); sketchup.start()">개구부 클릭해서 넣기</button>
<div class="tip">꼭지점을 클릭하고 맞은편 대각선 꼭지점을 클릭하면 그 크기대로 들어갑니다 (방향은 벽에 직각으로 고정). 어느 쪽부터 찍을지는 화면 아래 안내와 미리보기 선을 보세요.<br>옵션을 바꾸면 그다음 넣는 중문부터 적용됩니다.</div>
</div><div class="pv"><div id="pv"></div><div class="pvt">미리보기 (폭 1200 × 높이 2300 기준 예시)<br>실제로는 클릭한 개구부 치수에 맞춰 그려집니다.</div><div class="pvt" id="pvnote" style="color:#1a73e8"></div></div></div>
<script>
var O = #{JSON.generate(o)};
var ids = ['type','swing_layout','slide_count','slide_mount','bar','bar_h','glass_top','glass_bottom','muntin','muntin_v','muntin_h','muntin_zone','handle','mold','mold_t','sw'];
function el(i){ return document.getElementById(i); }
function fillForm(){
  for (var k=0;k<ids.length;k++){ var e=el(ids[k]); if(!e) continue;
    if (e.type=='checkbox'){ e.checked = !!O[ids[k]]; } else { e.value = O[ids[k]]; } }
  dim();
}
function gather(){
  var o={};
  for (var k=0;k<ids.length;k++){ var e=el(ids[k]); if(!e) continue;
    if (e.type=='checkbox'){ o[ids[k]] = e.checked; }
    else if (e.type=='number' || ids[k]=='slide_count'){ o[ids[k]] = parseInt(e.value,10) || 0; }
    else { o[ids[k]] = e.value; } }
  return o;
}
function dim(){
  var bar = el('bar').checked, mun = el('muntin').value, ty = el('type').value;
  el('swing_row').style.display = (ty=='swing') ? 'flex' : 'none';
  el('slide_row').style.display = (ty=='slide') ? 'flex' : 'none';
  el('mount_row').style.display = (ty=='slide') ? 'flex' : 'none';
  el('moldt_wrap').className = el('mold').checked ? '' : 'dim';
  el('barh_wrap').className = bar ? '' : 'dim';
  el('bot_row').className = 'row' + (bar ? '' : ' dim');
  el('mun_row').className = 'row' + (mun=='none' ? ' dim' : '');
  el('zone_row').className = 'row' + ((mun=='none' || !bar) ? ' dim' : '');
}
function gfill(t){
  if (t=='브론즈') return 'rgba(150,115,85,0.6)';
  if (t=='다크그레이') return 'rgba(70,75,80,0.68)';
  if (t=='미스트') return 'rgba(232,238,238,0.96)';
  if (t=='모루') return 'url(#moru)';
  if (t=='한지') return 'url(#hanji)';
  if (t=='패널') return '#ececec';
  return 'rgba(170,210,225,0.38)';
}
function draw(){
  var o = gather();
  var W=1200, H=2300, FR='#f3f3f3', LN='#333';
  var sw = Math.min(60, Math.max(15, o.sw||25));
  var trh = sw, brh = Math.max(sw+20, 45);
  var out = [], xmin = -60, xmax = W+60, ztop = H+50;
  function R(x, z0, w, z1, fill, extra){
    out.push('<rect x="'+x.toFixed(1)+'" y="'+(H-z1).toFixed(1)+'" width="'+w.toFixed(1)+'" height="'+(z1-z0).toFixed(1)+'" fill="'+fill+'" stroke="'+LN+'" stroke-width="3" '+(extra||'')+'/>');
  }
  function zone(xa, xb, za, zc, type, mun){
    R(xa, za, xb-xa, zc, gfill(type));
    if (!mun || o.muntin=='none') return;
    var k, nv = Math.min(60, Math.max(1, o.muntin_v||1)), nh = Math.min(60, Math.max(1, o.muntin_h||1));
    if (o.muntin=='v' || o.muntin=='grid'){ for (k=1;k<=nv;k++){ var x = xa+(xb-xa)*k/(nv+1); R(x-7.5, za, 15, zc, FR); } }
    if (o.muntin=='h' || o.muntin=='grid'){ for (k=1;k<=nh;k++){ var z = za+(zc-za)*k/(nh+1); R(xa, z-7.5, xb-xa, z+7.5, FR); } }
  }
  // 문짝 하나. hs: 손잡이 위치 ('L' 왼쪽 틀, 'R' 오른쪽 틀, 'Ri' 오른쪽 틀 안쪽, '' 없음)
  function leaf(x0, x1, zb, zt, hs){
    var xa = x0+sw, xb = x1-sw, gz0 = zb+brh, gz1 = zt-trh;
    if (o.bar){
      var bh = Math.min(gz1-150, Math.max(gz0+150, o.bar_h||900));
      zone(xa, xb, gz0, bh-sw/2, o.glass_bottom, o.muntin_zone=='all');
      zone(xa, xb, bh+sw/2, gz1, o.glass_top, true);
      R(xa, bh-sw/2, xb-xa, bh+sw/2, FR);
    } else {
      zone(xa, xb, gz0, gz1, o.glass_top, true);
    }
    R(x0, zb, sw, zt, FR); R(x1-sw, zb, sw, zt, FR);
    R(xa, zt-trh, xb-xa, zt, FR); R(xa, zb, xb-xa, zb+brh, FR);
    if (!hs) return;
    var hr = Math.min(8, Math.max(5, sw/2-4.5));
    var cx = (hs=='L') ? x0+sw/2 : (hs=='Ri' && o.handle=='pocket') ? x1-sw+hr+2.5 : x1-sw/2;
    if (o.handle=='pocket'){ R(cx-hr, 910, 2*hr, 1090, '#9a9a9e', 'rx="'+hr+'"'); }
    else if (o.handle=='bar'){ R(cx-6, 800, 12, 1200, '#b0b0b4', 'rx="5"'); }
    else if (o.handle=='lbar'){ R(cx-7, 886, 14, 1110, '#b0b0b4', 'rx="7"'); R(cx-15, 1095, 30, 1125, '#9a9a9e', 'rx="15"'); }
  }
  var W0 = W, H0 = H, M = (o.mold && o.type!='slide') ? Math.min(120, Math.max(10, o.mold_t||40)) : 0;
  // 안쪽 테두리 몰딩을 그리고, 그 안쪽으로 좌표를 옮긴다 (중문이 몰딩만큼 줄어듦)
  function mold(){
    if (!M) return;
    R(0, 0, M+6, H0, '#fafafa'); R(W0-M-6, 0, M+6, H0, '#fafafa'); R(M+6, H0-M-6, W0-2*M-12, H0, '#fafafa');
    out.push('<g transform="translate('+M+','+M+')">');
    W = W0-2*M; H = H0-M;
  }
  out.push('<defs><pattern id="moru" width="10" height="10" patternUnits="userSpaceOnUse"><rect width="10" height="10" fill="#e6f1f3"/><line x1="5" y1="0" x2="5" y2="10" stroke="#c3d6da" stroke-width="3"/></pattern><pattern id="hanji" width="90" height="90" patternUnits="userSpaceOnUse"><rect width="90" height="90" fill="#f8f8f7"/><path d="M5 20 Q30 5 60 28 M20 70 Q45 50 85 62 M40 8 Q52 40 30 85 M70 10 Q80 45 62 80 M2 48 Q25 42 44 58" fill="none" stroke="#dcdde0" stroke-width="2"/><path d="M12 84 Q40 72 66 88 M50 30 Q70 22 88 36" fill="none" stroke="#ffffff" stroke-width="2.5"/></pattern></defs>');
  var i, JT = 30, HH, zh;
  if (o.type=='swing'){
    HH = 40; zh = H-HH;
    mold();
    R(0, 0, JT, zh, FR); R(W-JT, 0, JT, zh, FR); R(0, zh, W, H, FR);
    var a = JT+8, b = W-JT-8, lv;
    if (o.swing_layout=='double'){ var m = (a+b)/2; lv = [[a, m-1.5, 'L'], [m+1.5, b, 'R']]; }
    else if (o.swing_layout=='asym'){ var c = a+(b-a)*0.68; lv = [[a, c-1.5, 'L'], [c+1.5, b, 'R']]; }
    else { lv = [[a, W-JT-3, 'L']]; }
    for (i=0;i<lv.length;i++){
      var hinge = lv[i][2], small = (o.swing_layout=='asym' && i==1);
      leaf(lv[i][0], lv[i][1], 8, zh-3, small ? '' : (hinge=='L' ? 'R' : 'L'));
      var xp = (hinge=='L') ? lv[i][0]+18 : lv[i][1]-18;
      R(xp-16, 0, 32, 3, '#8a8a8e', 'rx="2"'); R(xp-7, 2, 14, 8, '#8a8a8e');
      R(xp-16, zh-3, 32, zh, '#8a8a8e', 'rx="2"');
    }
  } else if (o.type=='slide'){
    var two = (o.slide_count==2), OV = 30, TOP = 20, zb = 10, ceil = (o.slide_mount!='wall'), rec = (o.slide_mount=='recess'), CH = H+150, zt = rec ? CH-4 : (ceil ? CH-58 : H+TOP);
    var xa = two ? -(OV+W/2+20) : -(OV+W+20), xb = two ? W+OV+W/2+20 : W+OV+20;
    xmin = xa-60; xmax = xb+60; ztop = rec ? CH+80 : (ceil ? CH+40 : H+TOP+110);
    if (ceil){ var cth = rec ? 70 : 30; out.push('<rect x="'+xmin+'" y="'+(H-CH-cth)+'" width="'+(xmax-xmin)+'" height="'+cth+'" fill="#e2e2e2" stroke="#999" stroke-width="3"/>'); }
    out.push('<rect x="0" y="0" width="'+W+'" height="'+H+'" fill="#fbfbfb" stroke="#999" stroke-width="4" stroke-dasharray="18 14"/>');
    if (o.mold){ var SM = Math.min(120, Math.max(10, o.mold_t||40)); R(0, 0, SM, H, '#fafafa'); R(W-SM, 0, SM, H, '#fafafa'); R(SM, H-SM, W-2*SM, H, '#fafafa'); }
    if (two){
      out.push('<rect x="'+(-OV-W/2)+'" y="'+(H-zt)+'" width="'+(W/2+OV-1)+'" height="'+(zt-zb)+'" fill="none" stroke="#1a73e8" stroke-width="4" stroke-dasharray="18 14"/>');
      out.push('<rect x="'+(W+1)+'" y="'+(H-zt)+'" width="'+(W/2+OV-1)+'" height="'+(zt-zb)+'" fill="none" stroke="#1a73e8" stroke-width="4" stroke-dasharray="18 14"/>');
      leaf(-OV, W/2-1, zb, zt, 'R'); leaf(W/2+1, W+OV, zb, zt, 'L');
    } else {
      out.push('<rect x="'+(-OV-W)+'" y="'+(H-zt)+'" width="'+(W+2*OV)+'" height="'+(zt-zb)+'" fill="none" stroke="#1a73e8" stroke-width="4" stroke-dasharray="18 14"/>');
      leaf(-OV, W+OV, zb, zt, 'R');
    }
    R(xa, zt+4, xb-xa, zt+58, '#c4c5c9');
    R(xa-5, zt+2.5, 5, zt+59.5, '#2e2e32'); R(xb, zt+2.5, 5, zt+59.5, '#2e2e32');
    R(xa, 0, xb-xa, 7, '#c4c5c9');
    R(xa-4, 0, 4, 8, '#2e2e32'); R(xb, 0, 4, 8, '#2e2e32');
  } else {
    HH = 45; zh = H-HH;
    mold();
    R(0, 0, JT, zh, FR); R(W-JT, 0, JT, zh, FR); R(0, zh, W, H, FR);
    var pw = (W - 2*JT + 2*sw)/3;
    for (i=0;i<3;i++){ var x0 = JT + i*(pw-sw); leaf(x0, x0+pw, 14, zh, i==2 ? 'Ri' : ''); }
  }
  if (M && o.type!='slide'){ out.push('</g>'); }
  out.unshift('<line x1="'+xmin+'" y1="'+H0+'" x2="'+xmax+'" y2="'+H0+'" stroke="#999" stroke-width="4"/>');
  document.getElementById('pv').innerHTML = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="'+xmin+' '+(H0-ztop)+' '+(xmax-xmin)+' '+(ztop+50)+'">'+out.join('')+'</svg>';
  var tips = { slide3: '3연동: 문짝 3장이 한쪽으로 모입니다. 테두리 몰딩만큼 안쪽으로 줄여서 개구부 안에 들어갑니다.',
               swing: '스윙: 위·아래 피벗 힌지. 프레임 깊이 55 고정. 클릭한 벽면 쪽으로 80도 열립니다.',
               slide: '슬라이딩: 상부 레일은 천장(또는 개구부 위 벽면), 하부 레일은 바닥. 점선이 열렸을 때 문 자리입니다 (옆 벽 공간 필요).' };
  document.getElementById('pvnote').textContent = tips[o.type] || '';
}
function send(){ dim(); draw(); sketchup.setopts(JSON.stringify(gather())); }
fillForm(); draw();
for (var k=0;k<ids.length;k++){ var e=el(ids[k]); if(e){ e.addEventListener('change', send); e.addEventListener('input', draw); } }
</script></body></html>
      HTML
    end

    def self.show
      if @dlg && @dlg.visible?
        @dlg.bring_to_front
        return
      end
      @dlg = UI::HtmlDialog.new(dialog_title: '중문', preferences_key: 'DabinJungmunPanel',
                                width: 330, height: 560, resizable: true,
                                style: UI::HtmlDialog::STYLE_UTILITY)
      @dlg.add_action_callback('setopts') do |_ctx, js|
        begin
          h = JSON.parse(js.to_s)
          DabinJungmun.save_opts(h) if h.is_a?(Hash)
        rescue StandardError => e
          DabinJungmun.log("옵션 저장 오류: #{e.message}")
        end
      end
      @dlg.add_action_callback('start') { |_ctx| DabinJungmun.start_insert }
      @dlg.set_html(html)
      @dlg.show
      @dlg.set_size(660, 640)
    end
  end

  # ---------------------------------------------------------------
  # 넣기 도구
  # ---------------------------------------------------------------
  class InsertTool
    HELPS = {
      'slide3' => '① 문짝이 모일 쪽 벽 아래 꼭지점 클릭 → ② 맞은편 위쪽 꼭지점 클릭 (찍은 크기대로)  (Esc: 다시 찍기)',
      'swing' => '① 힌지(큰 문짝) 쪽 벽 아래 꼭지점 클릭 → ② 맞은편 위쪽 꼭지점 클릭 (찍은 크기대로)  (Esc: 다시 찍기)',
      'slide' => '① 문이 열려 들어갈 쪽 벽 아래 꼭지점 클릭 → ② 맞은편 위쪽 꼭지점 클릭 (찍은 크기대로)  (Esc: 다시 찍기)'
    }.freeze
    NAMES = { 'slide3' => '3연동 중문', 'swing' => '스윙 중문', 'slide' => '슬라이딩 중문' }.freeze
    HELP = HELPS['slide3']

    def onSetCursor
      @@cursor ||= UI.create_cursor(File.join(File.dirname(__FILE__), 'cursor_insert.png'), 2, 2)
      UI.set_cursor(@@cursor)
    end

    def help
      t = HELPS[DabinJungmun.opts['type']] || HELP
      @p1 ? '② 맞은편 위쪽 꼭지점을 클릭하세요 - 찍은 폭·높이대로 들어갑니다. (바닥을 찍으면 높이는 천장까지)  (탭: 좌우 바꾸기 · Esc: 첫 점부터 다시)' : t
    end

    def activate
      @ip = Sketchup::InputPoint.new
      Detector.forget_flats
      @p1 = nil          # 첫 번째로 찍은 점
      @flip = false      # 탭으로 좌우를 뒤집었는지
      @n1 = []           # 첫 점 둘레 벽면의 방향들
      @fit = nil
      @pv = nil
      Sketchup.status_text = help
    end

    def deactivate(view)
      view.invalidate
    end

    def resume(view)
      Sketchup.status_text = help
      view.invalidate
    end

    # Esc: 첫 점을 찍은 상태면 처음으로 돌아간다
    def onCancel(_reason, view)
      @p1 = nil
      @fit = nil
      @pv = nil
      Sketchup.status_text = help
      view.invalidate
    end

    # 탭: 좌우(문이 열리는 방향)를 뒤집는다. 문 자리는 그대로 두고 문짝이 모이는·열리는 쪽만 반대로 한다. 한 번 더 누르면 돌아온다
    def turned(fit)
      return fit unless fit && @flip
      fit.merge(o: Geo.add(fit[:o], Geo.vs(fit[:u], fit[:w].to_f)), u: Geo.vs(fit[:u], -1.0))
    end

    def onKeyDown(key, _repeat, _flags, view)
      return false unless key == 9
      @flip = !@flip
      if @p1 && @ip && @ip.valid?
        @fit = turned(Detector.two_point(view.model, @p1, @ip.position, @n1))
        @pv = @fit ? preview(view.model) : nil
      end
      view.invalidate
      true
    end

    # 마우스 둘레의 세워진 면들이 향하는 방향 (첫 점을 찍을 때 한 번만 읽는다)
    def near_normals(view, x, y)
      ph = view.pick_helper
      ph.do_pick(x, y, 14)
      out = []
      ph.count.times do |i|
        f = ph.leaf_at(i)
        next unless f.is_a?(Sketchup::Face)
        next if ph.path_at(i).any? { |e| Detector.door_part?(e) }
        nv = f.normal.transform(ph.transformation_at(i))
        next unless nv.valid? && (nv.z / nv.length).abs < 0.05
        out << nv << nv.reverse
        break if out.size >= 24
      end
      out
    rescue StandardError
      []
    end

    def onMouseMove(_flags, x, y, view)
      @ip.pick(view, x, y)
      if @p1 && @ip.valid?
        @fit = turned(Detector.two_point(view.model, @p1, @ip.position, @n1))
        @pv = @fit ? preview(view.model) : nil
        view.tooltip = @fit ? "폭 #{DabinJungmun.to_mm(@fit[:w])} × 높이 #{DabinJungmun.to_mm(@fit[:h])}" : '맞은편 벽을 클릭하세요'
      else
        @fit = nil
        @pv = nil
        view.tooltip = @ip.tooltip
      end
      Sketchup.status_text = help
      view.invalidate
    end

    def onLButtonDown(_flags, x, y, view)
      @ip.pick(view, x, y)
      return UI.beep unless @ip.valid?
      if @p1.nil?
        @p1 = @ip.position
        @n1 = near_normals(view, x, y)
      else
        @fit = turned(Detector.two_point(view.model, @p1, @ip.position, @n1))
        if @fit
          DabinJungmun.build(view.model, @fit, DabinJungmun.opts)
          @p1 = nil
          @flip = false
          @fit = nil
          @pv = nil
        else
          DabinJungmun.log("인식 못 함: #{Detector.why}")
          UI.beep
        end
      end
      Sketchup.status_text = help
      view.invalidate
    end

    # 미리보기에 그릴 선들을 계산한다
    def preview(model)
      f = @fit
      opt = DabinJungmun.opts
      o = f[:o]; u = f[:u]; n = f[:n]; w = f[:w].to_f; h = f[:h].to_f; t = f[:t].to_f
      wmm = w * 25.4
      mm = 1.0.mm.to_f
      pt = lambda { |x, fz, z| Geo.add(o, Geo.vs(u, x * mm), Geo.vs(n, -fz * mm), Geo.vs(Z_AXIS, z * mm)) }
      hm = h * 25.4
      front = [pt.call(0, 0, 0), pt.call(wmm, 0, 0), pt.call(wmm, 0, hm), pt.call(0, 0, hm)]
      back = front.map { |q| Geo.add(q, Geo.vs(n, -t)) }
      res = { front: front, back: back, lines: [], strips: [], dashed: [], thick: [], note: nil,
              title: NAMES[opt['type']] || '중문' }
      az = [hm * 0.5, 1000.0].min
      arrow = lambda do |x_from, x_to, fz, z|
        hl = [(x_from - x_to).abs * 0.12, 80.0].max
        dir = x_to < x_from ? 1.0 : -1.0
        res[:lines] << pt.call(x_from, fz, z) << pt.call(x_to, fz, z)
        res[:lines] << pt.call(x_to, fz, z) << pt.call(x_to + dir * hl, fz, z + hl * 0.5)
        res[:lines] << pt.call(x_to, fz, z) << pt.call(x_to + dir * hl, fz, z - hl * 0.5)
      end
      t_mm = DabinJungmun.to_mm(t)
      ins = opt['type'] == 'slide' ? 0.0 : Common.inset_of(opt)
      case opt['type']
      when 'swing'
        Swing.layout(wmm - 2 * ins, opt['swing_layout']).each do |lf|
          lf = { x0: lf[:x0] + ins, x1: lf[:x1] + ins, hinge: lf[:hinge] }
          left = lf[:hinge] == :left
          xh = left ? lf[:x0] : lf[:x1]
          len = lf[:x1] - lf[:x0]
          arc = (0..12).map do |i|
            ang = i * (Swing::ANGLE * Math::PI / 180.0) / 12.0
            pt.call(xh + (left ? 1.0 : -1.0) * len * Math.cos(ang), -len * Math.sin(ang), 0)
          end
          res[:strips] << arc
          res[:lines] << pt.call(xh, 0, 0) << arc.last
          res[:thick] << pt.call(xh, 0, 0) << pt.call(xh, 0, hm)
        end
        res[:note] = '파란 호 방향으로 열림 (굵은 선이 피벗 힌지 쪽). 프레임 깊이 55 고정'
      when 'slide'
        count = opt['slide_count']
        fz = -26.0
        ztop, mount = Slide.door_top(model, f, opt)
        Slide.layout(wmm, count).each do |lf|
          z0 = 10.0; z1 = ztop
          closed = [pt.call(lf[:x0], fz, z0), pt.call(lf[:x1], fz, z0), pt.call(lf[:x1], fz, z1), pt.call(lf[:x0], fz, z1)]
          opened = [lf[:x0] + lf[:dx], lf[:x1] + lf[:dx]]
          res[:strips] << (closed + [closed[0]])
          res[:dashed] << [pt.call(opened[0], fz, z0), pt.call(opened[1], fz, z0), pt.call(opened[1], fz, z1), pt.call(opened[0], fz, z1), pt.call(opened[0], fz, z0)]
          cx = (lf[:x0] + lf[:x1]) / 2.0
          arrow.call(cx, cx + lf[:dx], fz, az)
        end
        xa, xb = Slide.track_range(wmm, count)
        rz = mount == :recess ? ztop + 4.0 : ztop + 31.0
        res[:thick] << pt.call(xa, fz, rz) << pt.call(xb, fz, rz)
        sp = Slide.space(model, f, opt)
        need = count == 2 ? (wmm / 2.0 + 50).round : (wmm + 50).round
        res[:note] = mount == :recess ? '점선 자리로 밀려서 열림 (굵은 선 자리의 천장 속에 레일이 매립됨)' : (mount == :ceiling ? '점선 자리로 밀려서 열림 (굵은 선이 천장 레일)' : '점선 자리로 밀려서 열림 (굵은 선이 개구부 위 벽면 레일)')
        res[:note] += '  ※ 천장을 찾지 못해 벽면에 답니다' if mount == :wall && opt['slide_mount'] != 'wall'
        bad = []
        bad << '클릭한 쪽' unless sp[:left]
        bad << '맞은편' unless sp[:right]
        res[:note] += "  ※ #{bad.join('·')} 옆 벽 공간 부족 (한쪽에 약 #{need}mm 필요)" unless bad.empty?
      else
        jt = 30.0
        sw = opt['sw'].to_f
        pw = (wmm - 2 * ins - 2 * jt + 2 * sw) / 3.0
        3.times do |i|
          fd = [85.0, 55.0, 25.0][i]
          x0 = ins + jt + i * (pw - sw)
          res[:lines] << pt.call(x0, fd, 0) << pt.call(x0 + pw, fd, 0)
        end
        arrow.call(wmm * 0.85, wmm * 0.15, 0, az)
        res[:thick] << front[0] << front[3]
        res[:note] = '화살표 쪽으로 열림 (굵은 선 쪽에 문짝이 모임)'
        res[:note] += "  ※ 벽이 프레임 깊이(110)보다 얇아 반대쪽으로 #{110 - t_mm}mm 나옵니다" if t_mm < 110
      end
      res
    rescue StandardError => e
      DabinJungmun.log("미리보기 오류: #{e.class}: #{e.message}")
      nil
    end

    def getExtents
      bb = Geom::BoundingBox.new
      bb.add(@p1) if @p1
      bb.add(@ip.position) if @ip && @ip.valid?
      pv = @pv
      if pv
        (pv[:front] + pv[:back] + pv[:lines] + pv[:thick] + pv[:strips].flatten + pv[:dashed].flatten).each { |q| bb.add(q) }
      end
      bb
    end

    def draw(view)
      @ip.draw(view) if @ip && @ip.valid? && @ip.display?
      if @p1
        view.draw_points([@p1], 10, 2, Sketchup::Color.new(230, 60, 40))          # 첫 점 표시
        if @ip && @ip.valid? && !@fit
          view.line_stipple = '-'; view.line_width = 2
          view.drawing_color = Sketchup::Color.new(230, 60, 40)
          view.draw(GL_LINES, [@p1, @ip.position])
          view.line_stipple = ''
        end
      end
      pv = @pv
      return unless pv && @fit
      view.line_stipple = ''
      view.line_width = 1
      view.drawing_color = Sketchup::Color.new(120, 120, 120)
      view.draw(GL_LINE_LOOP, pv[:back])
      view.line_width = 3
      view.drawing_color = Sketchup::Color.new(230, 60, 40)
      view.draw(GL_LINE_LOOP, pv[:front])
      view.drawing_color = Sketchup::Color.new(40, 110, 230)
      view.line_width = 4
      view.draw(GL_LINES, pv[:lines]) unless pv[:lines].empty?
      view.line_width = 3
      pv[:strips].each { |st| view.draw(GL_LINE_STRIP, st) }
      view.line_stipple = '-'
      view.line_width = 2
      pv[:dashed].each { |st| view.draw(GL_LINE_STRIP, st) }
      view.line_stipple = ''
      view.line_width = 7
      view.draw(GL_LINES, pv[:thick]) unless pv[:thick].empty?
      sc = view.screen_coords(pv[:front][2])
      txt = "#{pv[:title]}  폭 #{DabinJungmun.to_mm(@fit[:w])} × 높이 #{DabinJungmun.to_mm(@fit[:h])} / #{@fit[:corner] ? "틀 깊이 #{DabinJungmun.to_mm(@fit[:t])}" : "벽 #{DabinJungmun.to_mm(@fit[:t])}"}#{@fit[:auto_h] == false ? ' · 높이 2300(위쪽 꼭지점을 찍으면 그 높이대로)' : ''}"
      view.draw_text(Geom::Point3d.new(sc.x + 10, sc.y - 20, 0), txt)
      view.draw_text(Geom::Point3d.new(sc.x + 10, sc.y - 2, 0), pv[:note]) if pv[:note]
    end
  end

  # ---------------------------------------------------------------
  # 열기/닫기 도구
  # ---------------------------------------------------------------
  module Mover
    def self.subs(ents)
      ents.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
    end

    def self.find_door(view, x, y)
      ph = view.pick_helper
      ph.do_pick(x, y)
      (0...ph.count).each do |i|
        path = ph.path_at(i)
        next unless path
        g = path.find { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.get_attribute(DICT, 'door') }
        return g if g
      end
      nil
    end

    def self.toggle(model, door)
      open = door.get_attribute(DICT, 'open') ? true : false
      model.start_operation('중문 열기/닫기', true)
      door.make_unique if door.definition.instances.size > 1
      subs(door.definition.entities).each do |pg|
        dx = pg.get_attribute(DICT, 'slide_dx')
        if dx
          pg.transform!(Geom::Transformation.translation(Geom::Vector3d.new(open ? -dx.to_f : dx.to_f, 0, 0)))
        end
        rot = pg.get_attribute(DICT, 'rot')
        if rot
          deg = rot[3].to_f * (open ? -1.0 : 1.0)
          pt = Geom::Point3d.new(rot[0].to_f, rot[1].to_f, rot[2].to_f)
          pg.transform!(Geom::Transformation.rotation(pt, Z_AXIS, deg * Math::PI / 180.0))
        end
      end
      door.set_attribute(DICT, 'open', !open)
      model.commit_operation
    rescue StandardError => e
      model.abort_operation
      UI.messagebox("중문을 움직이지 못했습니다.\n#{e.message}")
    end
  end

  class ToggleTool
    def onSetCursor
      @@cursor ||= UI.create_cursor(File.join(File.dirname(__FILE__), 'cursor_toggle.png'), 2, 2)
      UI.set_cursor(@@cursor)
    end

    def activate
      Sketchup.status_text = '넣은 중문을 클릭하면 열리고, 다시 클릭하면 닫힙니다.'
    end

    def resume(_view)
      Sketchup.status_text = '넣은 중문을 클릭하면 열리고, 다시 클릭하면 닫힙니다.'
    end

    def onLButtonDown(_flags, x, y, view)
      door = Mover.find_door(view, x, y)
      if door
        Mover.toggle(view.model, door)
      else
        UI.beep
      end
      view.invalidate
    end
  end

  def self.start_insert
    return unless License.require_license
    Sketchup.active_model.select_tool(InsertTool.new)
  end

  # 버튼: 옵션창을 띄우고 바로 넣기 도구를 켠다
  def self.start
    return unless License.require_license
    begin
      Panel.show
    rescue StandardError => e
      log("옵션창 오류: #{e.class}: #{e.message}")
    end
    start_insert
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    dir = File.dirname(__FILE__)
    m = UI.menu('Extensions').add_submenu('중문')
    tb = UI::Toolbar.new('중문')
    c1 = UI::Command.new('중문 넣기') { DabinJungmun.start }
    c1.small_icon = c1.large_icon = File.join(dir, 'icon_insert.png')
    c1.tooltip = '중문 넣기 (옵션 선택)'
    c1.status_bar_text = '옵션을 고른 뒤 벽 아래 꼭지점과 맞은편 벽을 클릭해 중문을 넣습니다.'
    c2 = UI::Command.new('중문 열기/닫기') { Sketchup.active_model.select_tool(DabinJungmun::ToggleTool.new) if DabinJungmun::License.require_license }
    c2.small_icon = c2.large_icon = File.join(dir, 'icon_toggle.png')
    c2.tooltip = '중문 열기/닫기'
    c2.status_bar_text = '넣은 중문을 클릭하면 열리고 닫힙니다.'
    [c1, c2].each { |c| tb.add_item(c); m.add_item(c) }
    m.add_item('라이선스 등록') { DabinJungmun::License.show_dialog }
    tb.get_last_state == TB_NEVER_SHOWN ? tb.show : tb.restore
  end
end

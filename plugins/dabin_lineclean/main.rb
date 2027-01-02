# encoding: UTF-8
# 선 정리: 끊긴 선을 하나로 합치고, 필요 없는 선을 한 번에 지운다.
#   1) 같은 평면의 면을 쓸데없이 나누는 선  → 지워서 면을 하나로 (재질·태그가 다른 면 사이의 선, 무늬 자리가 다른 면 사이의 선은 남긴다)
#   2) 아무 면에도 안 붙어 혼자 떠 있는 선, 면 밖 · 면 안으로 삐져나온 선 → 지운다
#   3) 한 줄인데 여러 토막으로 끊긴 선     → 하나로 합친다 (호·원은 건드리지 않는다)
# 버튼을 누르면 지울 선(빨강 · 주황)과 합칠 자리(파란 점)를 먼저 보여 주고, 작은 창의 [정리하기]를 눌러야 지운다.
# 고른 것이 있으면 고른 것만, 없으면 지금 보고 있는 모델 전체를 본다. 잠긴 것 · 숨긴 것 · 꺼 둔 태그 · 루비가 만든 제품은 건드리지 않는다.
# 되돌리기(Ctrl+Z) 한 번으로 되돌릴 수 있다.
require 'sketchup.rb'
require 'json'

module DabinLineClean
  DICT = 'DabinLineClean' unless defined?(DICT)
  TOL = 0.001 unless defined?(TOL)            # 같은 평면 · 한 줄로 보는 오차 (인치)
  DRAW_MAX = 30_000 unless defined?(DRAW_MAX) # 화면에 그리는 선 개수 한도 (너무 많으면 느려진다)

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now.strftime('%Y-%m-%d %H:%M:%S')} #{msg}") }
  rescue StandardError
    nil
  end

  def self.opt
    @opt ||= { 'div' => Sketchup.read_default(DICT, 'div', true) != false,
               'stray' => Sketchup.read_default(DICT, 'stray', true) != false,
               'merge' => Sketchup.read_default(DICT, 'merge', true) != false }
  end

  def self.set_opt(k, v)
    return unless opt.key?(k)
    opt[k] = v ? true : false
    Sketchup.write_default(DICT, k, opt[k])
  end

  class << self
    attr_accessor :tool, :found
  end

  # ---------------------------------------------------------------
  # 찾기
  # ---------------------------------------------------------------
  module Scan
    def self.inst?(e)
      e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
    end

    # 건드리지 않는 묶음: 잠긴 것 · 숨긴 것 · 꺼 둔 태그 · 루비가 만든 것 (제품 · 가구 · 몰딩 등은 만든 모양 그대로 둔다)
    def self.skip?(e)
      return true if e.hidden? || (e.layer && !e.layer.visible?)
      return true if e.respond_to?(:locked?) && e.locked?
      [e, e.definition].any? { |x| (ds = x.attribute_dictionaries) && ds.any? { |d| d.name.to_s =~ /\ADabin/i } }
    rescue StandardError
      true
    end

    # 볼 곳들: [{ ents:, trs: [화면에 그릴 때 쓰는 변환…], only: 이 선들만(없으면 전부) }]
    def self.targets(model)
      out = {}
      add = lambda do |key, ents, tr, only|
        t = (out[key] ||= { ents: ents, trs: [], only: only })
        t[:trs] << tr if t[:trs].size < 50
        t
      end
      walk = lambda do |ents, tr, depth|
        ents.each do |e|
          next unless inst?(e)
          next if skip?(e)
          d = e.definition
          next if d.image?
          fresh = !out.key?(d)
          add.call(d, d.entities, tr * e.transformation, nil)
          walk.call(d.entities, tr * e.transformation, depth + 1) if fresh && depth < 12
        end
      end
      root = model.active_entities
      rtr = model.edit_transform
      sel = model.selection.to_a
      if sel.empty?
        add.call(:root, root, rtr, nil)
        walk.call(root, rtr, 0)
      else
        edges = sel.grep(Sketchup::Edge) + sel.grep(Sketchup::Face).flat_map(&:edges)
        add.call(:root, root, rtr, edges.uniq) unless edges.empty?
        sel.each do |e|
          next unless inst?(e)
          next if skip?(e) || e.definition.image?
          fresh = !out.key?(e.definition)
          add.call(e.definition, e.definition.entities, rtr * e.transformation, nil)
          walk.call(e.definition.entities, rtr * e.transformation, 1) if fresh
        end
      end
      [out.values, !sel.empty?]
    end

    # 무늬(텍스처) 자리가 두 면에서 이어지는가: 세 점에서 무늬 좌표가 같으면 같은 자리다
    def self.same_uv?(f1, f2, edge, front)
      m = front ? f1.material : f1.back_material
      return true unless m && m.texture
      third = f2.vertices.find { |v| !edge.vertices.include?(v) }
      return true unless third
      h1 = f1.get_UVHelper(front, !front)
      h2 = f2.get_UVHelper(front, !front)
      [edge.start.position, edge.end.position, third.position].all? do |p|
        a = front ? h1.get_front_UVQ(p) : h1.get_back_UVQ(p)
        b = front ? h2.get_front_UVQ(p) : h2.get_back_UVQ(p)
        qa = a.z.abs < 1.0e-9 ? 1.0 : a.z
        qb = b.z.abs < 1.0e-9 ? 1.0 : b.z
        (a.x / qa - b.x / qb).abs < 1.0e-3 && (a.y / qa - b.y / qb).abs < 1.0e-3
      end
    rescue StandardError
      false
    end

    # 이 선이 같은 평면의 두 면을 쓸데없이 나누고 있는가
    def self.divider?(e)
      fs = e.faces
      return false unless fs.size == 2
      a, b = fs
      return false unless a.normal.samedirection?(b.normal)
      return false unless a.material == b.material && a.back_material == b.back_material && a.layer == b.layer
      pl = a.plane
      return false unless b.vertices.all? { |v| v.position.distance_to_plane(pl).abs < TOL }
      same_uv?(a, b, e, true) && same_uv?(a, b, e, false)
    rescue StandardError
      false
    end

    # 이 선이 면의 테두리가 아니라, 면 안으로 삐져 들어와 멈춘 선인가 (선 양쪽이 다 같은 면 안)
    def self.inside?(e)
      f = e.faces.first
      a = e.start.position
      b = e.end.position
      d = b - a
      return false if d.length < TOL
      side = f.normal * d
      return false if side.length < TOL
      side.length = [0.01, d.length.to_f / 4].min
      m = Geom.linear_combination(0.5, a, 0.5, b)
      [m.offset(side), m.offset(side.reverse)].all? { |q| f.classify_point(q) == Sketchup::Face::PointInside }
    rescue StandardError
      false
    end

    # 이 꼭짓점에서 두 선이 한 줄로 이어져 있는가 (gone = 곧 지워질 선들)
    def self.split_at?(v, gone)
      es = v.edges
      es = es.reject { |x| gone.key?(x) } unless gone.empty?
      return false unless es.size == 2
      a, b = es
      return false if a.curve || b.curve                                   # 호 · 원은 그대로 둔다
      return false unless a.soft? == b.soft? && a.smooth? == b.smooth? && a.hidden? == b.hidden? && a.layer == b.layer && a.material == b.material
      va = a.other_vertex(v).position - v.position
      vb = b.other_vertex(v).position - v.position
      return false if va.length < TOL || vb.length < TOL
      va.normalize!
      vb.normalize!
      (va % vb) < -1.0 + 1.0e-7                                              # 정반대 방향 = 한 줄
    rescue StandardError
      false
    end

    # 한 곳에서 찾는다 → { div: [선…], stray: [선…], merge: [꼭짓점…] }
    def self.find(t, o)
      edges = t[:only] ? t[:only].select(&:valid?) : t[:ents].grep(Sketchup::Edge)
      div = []; stray = []
      # 면이 하나도 없는 묶음은 선으로만 그린 그림(도면 · 기호)이다 → 거기 선은 '떠 있는 선'으로 보지 않는다 (직접 고른 선은 본다)
      lines_only = t[:only].nil? && t[:ents].grep(Sketchup::Face).empty?
      edges.each do |e|
        fs = e.faces.size
        if fs.zero?
          stray << e if o['stray'] && !lines_only
        elsif fs == 1
          stray << e if o['stray'] && inside?(e)
        elsif fs == 2 && o['div']
          div << e if divider?(e)
        end
      end
      merge = []
      if o['merge']
        gone = {}
        (div + stray).each { |e| gone[e] = true }
        seen = {}
        edges.each do |e|
          next if gone.key?(e)
          e.vertices.each do |v|
            next if seen.key?(v)
            seen[v] = true
            merge << v if split_at?(v, gone)
          end
        end
      end
      { div: div, stray: stray, merge: merge }
    end

    # 모델에서 찾는다 → { list: [[곳, 찾은 것]…], sel:, n: { div:, stray:, merge: } }
    def self.run(model)
      ts, sel = targets(model)
      o = DabinLineClean.opt
      list = ts.map { |t| [t, find(t, o)] }
      n = { div: 0, stray: 0, merge: 0 }
      list.each { |_, f| n.each_key { |k| n[k] += f[k].size } }
      { list: list, sel: sel, n: n }
    end
  end

  # ---------------------------------------------------------------
  # 지우고 합치기
  # ---------------------------------------------------------------
  module Clean
    # 끊긴 선 합치기: 그 꼭짓점에 아주 짧은 선을 하나 달았다가 지우면 SketchUp 이 두 토막을 한 선으로 이어 준다
    def self.heal(ents, verts)
      tmp = []
      verts.each do |v|
        next unless v.valid?
        es = v.edges
        next unless es.size == 2
        dir = es[0].other_vertex(v).position - v.position
        next if dir.length < TOL
        f = v.faces.first
        side = f ? f.normal : dir.axes[0]                    # 면이 있으면 면 밖으로, 없으면 선과 직각으로
        side = dir.axes[0] if side.parallel?(dir)
        side.length = 0.05
        ln = ents.add_line(v.position, v.position.offset(side))
        tmp << ln if ln
      end
      ents.erase_entities(tmp.select(&:valid?)) unless tmp.empty?
    end

    # → [지운 선 수, 합친 자리 수]
    def self.run(model)
      o = DabinLineClean.opt
      ts, = Scan.targets(model)
      gone = 0; merged = 0
      model.start_operation('선 정리', true)
      begin
        ts.each do |t|
          f = Scan.find(t, o.merge('merge' => false))
          del = (f[:div] + f[:stray]).select(&:valid?)
          # 지운 선의 양 끝은 새로 '끊긴 선'이 될 수 있는 자리다 → 지우기 전에 자리를 적어 둔다
          near = del.flat_map(&:vertices).uniq
          unless del.empty?
            gone += del.size
            t[:ents].erase_entities(del)
          end
          next unless o['merge']
          edges = t[:only] ? t[:only].select(&:valid?) : t[:ents].grep(Sketchup::Edge)
          vs = (edges.flat_map(&:vertices) + near.select(&:valid?)).uniq.select { |v| v.valid? && Scan.split_at?(v, {}) }
          next if vs.empty?
          before = t[:ents].grep(Sketchup::Edge).size
          heal(t[:ents], vs)
          merged += [before - t[:ents].grep(Sketchup::Edge).size, 0].max
        end
        model.commit_operation
      rescue StandardError => e
        model.abort_operation
        DabinLineClean.log("정리 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        raise
      end
      DabinLineClean.log("정리: 지운 선 #{gone} · 합친 자리 #{merged}")
      [gone, merged]
    end
  end

  # ---------------------------------------------------------------
  # 도구: 지울 선 · 합칠 자리를 화면에 보여 준다
  # ---------------------------------------------------------------
  class Tool
    RED = Sketchup::Color.new(230, 50, 40) unless defined?(RED)
    ORANGE = Sketchup::Color.new(240, 150, 20) unless defined?(ORANGE)
    BLUE = Sketchup::Color.new(30, 110, 230) unless defined?(BLUE)

    def activate
      DabinLineClean.tool = self
      rescan
    end

    def deactivate(view)
      DabinLineClean.tool = nil if DabinLineClean.tool == self
      view.invalidate
    end

    def resume(view)
      view.invalidate
    end

    # 다시 찾고, 화면에 그릴 점들을 만들어 둔다 (모델 좌표)
    def rescan
      model = Sketchup.active_model
      r = Scan.run(model)
      DabinLineClean.found = r
      @div = []; @stray = []; @pts = []
      @bb = Geom::BoundingBox.new
      r[:list].each do |t, f|
        t[:trs].each do |tr|
          f[:div].each { |e| seg(@div, e, tr) }
          f[:stray].each { |e| seg(@stray, e, tr) }
          f[:merge].each do |v|
            next if @pts.size >= DRAW_MAX
            p = v.position.transform(tr)
            @pts << p
            @bb.add(p)
          end
        end
      end
      n = r[:n]
      Sketchup.status_text = "선 정리: 필요 없는 선 #{n[:div]}개 · 떠 있는 · 삐져나온 선 #{n[:stray]}개 · 합칠 자리 #{n[:merge]}곳 — 작은 창의 [정리하기]를 누르면 지웁니다."
      Sketchup.active_model.active_view.invalidate
      Panel.push
    rescue StandardError => e
      DabinLineClean.log("찾기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
    end

    def seg(arr, e, tr)
      return if arr.size >= DRAW_MAX * 2
      a = e.start.position.transform(tr); b = e.end.position.transform(tr)
      arr << a << b
      @bb.add(a); @bb.add(b)
    end

    def getExtents
      @bb || Geom::BoundingBox.new
    end

    def draw(view)
      view.line_stipple = ''
      unless @div.nil? || @div.empty?
        view.line_width = 4
        view.drawing_color = RED
        view.draw(GL_LINES, @div)
      end
      unless @stray.nil? || @stray.empty?
        view.line_width = 4
        view.drawing_color = ORANGE
        view.draw(GL_LINES, @stray)
      end
      view.draw_points(@pts, 9, 2, BLUE) unless @pts.nil? || @pts.empty?
    rescue StandardError => e
      DabinLineClean.log("그리기 오류: #{e.class}: #{e.message}")
    end

    # 실행 중 마우스: 기본 화살표 + 오른쪽 아래 이 루비 아이콘
    def onSetCursor
      k = self.class
      c = k.instance_variable_get(:@dabin_cur)
      if c.nil?
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        c = File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : false
        k.instance_variable_set(:@dabin_cur, c)
      end
      UI.set_cursor(c) if c
    end
  end

  # ---------------------------------------------------------------
  # 작은 창
  # ---------------------------------------------------------------
  module Panel
    HTML = <<-'HTML'.freeze unless defined?(HTML)
<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8"><style>
*{box-sizing:border-box}body{margin:0;padding:12px 14px;font-family:'Malgun Gothic','맑은 고딕',sans-serif;font-size:14px;color:#1f2733;background:#fff;user-select:none}
.r{display:flex;align-items:center;gap:9px;padding:9px 0;border-bottom:1px solid #eef0f3;cursor:pointer}
.r input{width:17px;height:17px;flex:none}
.r i{width:14px;height:14px;border-radius:3px;flex:none}
.r b{flex:1;font-weight:normal}
.r u{text-decoration:none;font-weight:bold;font-size:16px;white-space:nowrap}
.sc{padding:9px 0 2px;font-size:12px;color:#6a7484}
.row{display:flex;gap:8px;margin-top:10px}
button{flex:1;height:38px;border-radius:8px;border:1px solid #c5cad3;background:#fff;font:inherit;cursor:pointer}
button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
button:disabled{opacity:.45;cursor:default}
#msg{margin-top:9px;min-height:18px;font-size:13px;color:#1f64d6}
</style></head><body>
<label class="r"><input type="checkbox" id="c_div" onchange="sketchup.set('div',this.checked)"><i style="background:#e6322a"></i><b>면을 나누는 필요 없는 선</b><u id="n_div">0개</u></label>
<label class="r"><input type="checkbox" id="c_stray" onchange="sketchup.set('stray',this.checked)"><i style="background:#f09614"></i><b>떠 있는 선 · 삐져나온 선</b><u id="n_stray">0개</u></label>
<label class="r"><input type="checkbox" id="c_merge" onchange="sketchup.set('merge',this.checked)"><i style="background:#1e6ee6;border-radius:50%"></i><b>끊긴 선 합치기</b><u id="n_merge">0곳</u></label>
<div class="sc" id="sc"></div>
<div class="row"><button onclick="sketchup.find()">다시 찾기</button><button class="ok" id="go" onclick="sketchup.clean()">정리하기</button></div>
<div id="msg"></div>
<script>
function el(i){return document.getElementById(i);}
function setD(d){
  ['div','stray','merge'].forEach(function(k){el('c_'+k).checked=!!d.opt[k];});
  el('n_div').textContent=d.n.div.toLocaleString()+'개';
  el('n_stray').textContent=d.n.stray.toLocaleString()+'개';
  el('n_merge').textContent=d.n.merge.toLocaleString()+'곳';
  el('sc').textContent=d.sel?'고른 것만 봅니다':'모델 전체를 봅니다 (잠긴 것 · 숨긴 것은 빼고)';
  el('go').disabled=(d.n.div+d.n.stray+d.n.merge)==0;
  if(d.msg!==undefined)el('msg').textContent=d.msg;
}
sketchup.ready();
</script></body></html>
    HTML

    def self.push(msg = nil)
      return unless @dlg && @dlg.visible?
      r = DabinLineClean.found || { n: { div: 0, stray: 0, merge: 0 }, sel: false }
      d = { opt: DabinLineClean.opt, n: r[:n], sel: r[:sel] }
      d[:msg] = msg unless msg.nil?
      @dlg.execute_script("setD(#{d.to_json})")
    rescue StandardError => e
      DabinLineClean.log("창 갱신 오류: #{e.class}: #{e.message}")
    end

    # 도구가 켜져 있으면 다시 찾고, 꺼져 있으면(스페이스로 나간 뒤) 다시 켠다 → 창에서 누르면 언제나 바로 된다
    def self.find
      if DabinLineClean.tool
        DabinLineClean.tool.rescan
      else
        Sketchup.active_model.select_tool(Tool.new)
      end
    end

    def self.show
      if @dlg && @dlg.visible?
        @dlg.bring_to_front
        return
      end
      @dlg = UI::HtmlDialog.new(dialog_title: '선 정리', preferences_key: 'DabinLineClean', width: 340, height: 290, resizable: true,
                                style: UI::HtmlDialog::STYLE_UTILITY)
      dlg = @dlg
      dlg.add_action_callback('ready') { |_c| Panel.push('') }
      dlg.add_action_callback('set') do |_c, k, v|
        DabinLineClean.set_opt(k.to_s, v)
        Panel.find
      end
      dlg.add_action_callback('find') { |_c| Panel.find; Panel.push('') }
      dlg.add_action_callback('clean') do |_c|
        begin
          gone, merged = Clean.run(Sketchup.active_model)
          Panel.find
          Panel.push(gone.zero? && merged.zero? ? '정리할 것이 없습니다.' : "정리했습니다: 선 #{gone}개 지움 · #{merged}곳 합침  (Ctrl+Z 로 되돌리기)")
        rescue StandardError => e
          Panel.push("정리하지 못했습니다: #{e.message}")
        end
      end
      dlg.set_html(HTML)
      dlg.center
      dlg.show
    end
  end

  def self.start
    Panel.show
    Sketchup.active_model.select_tool(Tool.new)
  end

  unless file_loaded?(__FILE__)
    cmd = UI::Command.new('선 정리') { DabinLineClean.start }
    ic = File.join(File.dirname(__FILE__), 'icon.png')
    cmd.small_icon = ic
    cmd.large_icon = ic
    cmd.tooltip = '선 정리'
    cmd.status_bar_text = '끊긴 선을 하나로 합치고, 필요 없는 선을 한 번에 지웁니다. 지울 선을 먼저 보여 줍니다.'
    tb = UI::Toolbar.new('선 정리')
    tb.add_item(cmd)
    tb.restore
    UI.menu('Extensions').add_item(cmd)
    file_loaded(__FILE__)
  end
end

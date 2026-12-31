# encoding: UTF-8
# 다빈 거울: 벽에 그려 둔 네모(세로 면)를 클릭하면 그 크기에 꽉 차는 거울을 만든다.
#   모양 : 직각(네모 그대로) / 아치(위가 반원) / 비정형 3가지(물결 · 조약돌 · 구름)
#   두께 : 8mm (설정창에서 바꿀 수 있다). 벽 면에서 방 쪽으로 그 두께만큼 나온다
#   만들어지는 것은 거울 색이 들어간 한 묶음이다 (거울은 제품이라 색이 있다). 제안서 루비는 묶음에 적어 둔 기록(DabinMirror)을 읽는다
require 'sketchup.rb'
require 'json'

module DabinMirror
  DICT = 'DabinMirror' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)
  MIN = 150.0 unless defined?(MIN)          # 이보다 작은 네모는 거울 자리로 보지 않는다 (mm)

  # 거울 테두리 모양 (SketchUp 과 상관없는 계산만) — 가로 w, 세로 h (mm) 안에 꽉 차는 점들 [[u, v], …] 을 시계 반대 방향으로 돌려준다
  module Shapes
    NAMES = { 'rect' => '직각', 'arch' => '아치', 'wave' => '비정형 물결', 'pebble' => '비정형 조약돌', 'cloud' => '비정형 구름' }.freeze unless defined?(NAMES)
    # 곡선을 나누는 수 — 가까이서 봐도 각이 안 보이게 촘촘히 (옆면 선은 모두 부드럽게 처리되어 안 보인다)
    remove_const(:SEG) if const_defined?(:SEG) && SEG != 240
    remove_const(:ARC) if const_defined?(:ARC) && ARC != 96
    SEG = 240 unless defined?(SEG)          # 비정형 테두리
    ARC = 96 unless defined?(ARC)           # 아치(반원)

    # 비정형: 둥근 네모(슈퍼타원)를 바탕으로 가장자리를 느리게 출렁이게 한다. [바탕의 각짐, [[몇 번 출렁, 크기, 어긋남], …]]
    BLOBS = {
      'wave'   => [2.5, [[3, 0.085, 0.6], [5, 0.035, -1.1]]],
      'pebble' => [2.2, [[1, 0.110, 0.9], [2, 0.070, -0.4], [3, 0.030, 1.9]]],
      'cloud'  => [2.1, [[4, 0.085, 0.3], [6, 0.045, 2.0], [2, 0.050, 1.0]]]
    }.freeze unless defined?(BLOBS)

    def self.outline(shape, w, h)
      case shape
      when 'arch' then arch(w, h)
      when 'wave', 'pebble', 'cloud' then blob(shape, w, h)
      else [[0.0, 0.0], [w, 0.0], [w, h], [0.0, h]]
      end
    end

    # 아치: 위쪽이 반원 (반지름 = 가로의 절반). 세로가 가로의 절반보다 낮으면 낮은 아치가 된다
    def self.arch(w, h)
      r = w / 2.0
      rise = [r, h].min
      pts = [[0.0, 0.0], [w, 0.0]]
      (0..ARC).each do |i|
        a = Math::PI * i / ARC
        q = [r + r * Math.cos(a), (h - rise) + rise * Math.sin(a)]
        pts << q unless pts.any? { |x, y| (x - q[0]).abs < 1.0e-6 && (y - q[1]).abs < 1.0e-6 }          # 세로가 낮아 아치가 바닥까지 내려오면 아래 구석과 겹친다
      end
      pts
    end

    def self.blob(shape, w, h)
      n, waves = BLOBS[shape]
      raw = (0...SEG).map do |i|
        t = 2.0 * Math::PI * i / SEG
        c = Math.cos(t); s = Math.sin(t)
        base = (c.abs**n + s.abs**n)**(-1.0 / n)
        m = 1.0 + waves.inject(0.0) { |sum, (k, amp, ph)| sum + amp * Math.sin(k * t + ph) }
        [base * m * c, base * m * s]
      end
      xs = raw.map(&:first); ys = raw.map(&:last)
      x0 = xs.min; y0 = ys.min; sx = w / (xs.max - x0); sy = h / (ys.max - y0)
      raw.map { |x, y| [(x - x0) * sx, (y - y0) * sy] }
    end

    # 테두리의 점마다, 그 점에서 벽 쪽으로 가는 모서리 선을 부드럽게(안 보이게) 할지
    def self.soft?(shape, i, pts)
      case shape
      when 'arch' then i >= 2          # 아래 두 구석만 선이 보인다
      when 'wave', 'pebble', 'cloud' then true
      else false
      end
    end
  end

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  def self.opt
    s = Sketchup.read_default(DICT, 'shape', 'rect').to_s
    t = Sketchup.read_default(DICT, 'thick', 8).to_f
    { shape: Shapes::NAMES.key?(s) ? s : 'rect', t: t >= 2.0 && t <= 50.0 ? t : 8.0 }
  end

  def self.kind_name(shape)
    "#{Shapes::NAMES[shape]} 거울"
  end

  def self.label(w, h, o = opt)
    "#{kind_name(o[:shape])} #{w.round} × #{h.round} · #{o[:t] == o[:t].round ? o[:t].round : o[:t]}T"
  end

  class << self
    attr_accessor :tool          # 지금 켜져 있는 거울 도구 (꺼져 있으면 nil)
  end

  module Builder
    def self.mat(model, name, rgb)
      m = model.materials[name]
      unless m
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(*rgb)
      end
      m
    end

    # 거울 면 재질: 소스 보관함 욕실장(플랩장 · 슬라이드장)의 거울과 같은 것 — 밝은 은회색에 비스듬한 빛 번짐 무늬 (tex/mirror.png)
    def self.glass(model)
      m = model.materials['DB 거울 Mirror'] || model.materials.add('DB 거울 Mirror')
      f = File.join(File.dirname(__FILE__), 'tex', 'mirror.png')
      if m.texture.nil? && File.exist?(f)
        m.color = Sketchup::Color.new(230, 230, 230)
        m.texture = f
        m.texture.size = [800.0 * MM, 800.0 * MM] if m.texture
      elsif m.texture.nil?
        m.color = Sketchup::Color.new(203, 218, 226)
      end
      m
    rescue StandardError
      mat(model, 'DB 거울 Mirror', [203, 218, 226])
    end

    # fr = { o: 네모의 왼쪽 아래 구석, right: 가로 방향, out: 방 쪽으로 나오는 방향 } (모두 모델 좌표)
    def self.build(model, fr, w, h, o)
      up = Geom::Vector3d.new(0, 0, 1)
      inv = model.edit_transform.inverse          # 묶음 안에 들어가 작업 중일 때도 제자리에 생기게
      at = lambda do |u, v, d|
        Geom::Point3d.new(fr[:o].x + fr[:right].x * u * MM + fr[:out].x * d * MM,
                          fr[:o].y + fr[:right].y * u * MM + fr[:out].y * d * MM,
                          fr[:o].z + v * MM).transform(inv)
      end
      out = fr[:out].transform(inv)
      outline = Shapes.outline(o[:shape], w, h)
      grp = model.active_entities.add_group
      ents = grp.entities
      face = ents.add_face(outline.map { |u, v| at.call(u, v, 0.0) })
      raise '거울 면을 만들지 못했습니다' unless face
      face.reverse! if face.normal % out < 0
      face.pushpull(o[:t] * MM)
      glass = Builder.glass(model)
      edge = mat(model, 'DB 거울 단면', [128, 156, 160])
      ents.grep(Sketchup::Face).each do |f|
        f.material = f.normal.parallel?(out) ? glass : edge
        f.back_material = f.material
        next unless f.material == glass && glass.texture
        # 빛 번짐 무늬 한 장이 거울 전체(가로 × 세로)에 걸치게 놓는다 → 큰 거울에서도 무늬가 되풀이되지 않는다
        d = f.normal % out > 0 ? o[:t] : 0.0
        begin
          f.position_material(glass, [at.call(0.0, 0.0, d), Geom::Point3d.new(0, 0, 0), at.call(w, 0.0, d), Geom::Point3d.new(1, 0, 0),
                                      at.call(w, h, d), Geom::Point3d.new(1, 1, 0), at.call(0.0, h, d), Geom::Point3d.new(0, 1, 0)], true)
        rescue StandardError
          nil
        end
      end
      # 둥근 테두리에서 벽 쪽으로 가는 모서리 선은 부드럽게 (선이 남지 않게). 직각 구석의 선만 남긴다
      back = outline.map { |u, v| at.call(u, v, 0.0) }
      ents.grep(Sketchup::Edge).each do |e|
        next unless e.line[1].parallel?(out)
        p0 = e.start.position; p1 = e.end.position
        i = (0...back.size).min_by { |k| [back[k].distance(p0), back[k].distance(p1)].min }
        next unless Shapes.soft?(o[:shape], i, outline)
        e.soft = true
        e.smooth = true
      end
      lb = DabinMirror.label(w, h, o)
      grp.name = lb
      grp.layer = model.layers['거울'] || model.layers.add('거울')          # 태그 '거울' (없으면 만든다)
      grp.set_attribute(DICT, 'shape', o[:shape])
      grp.set_attribute(DICT, 'w', w.round)
      grp.set_attribute(DICT, 'h', h.round)
      grp.set_attribute(DICT, 't', o[:t])
      grp.set_attribute(DICT, 'label', lb)
      grp
    end
  end

  class Tool
    def activate
      @ip = Sketchup::InputPoint.new
      @fr = nil
      @msg = nil
      DabinMirror.tool = self
      help
    end

    def deactivate(view)
      DabinMirror.tool = nil if DabinMirror.tool == self
      # 설정창은 닫지 않는다 (스페이스로 선택 도구로 나가도 창은 그대로 — 창에서 모양을 고르면 바로 다시 넣는 상태가 된다)
      view.invalidate
    end

    def resume(view)
      help
      view.invalidate
    end

    def help
      Sketchup.status_text = "거울 (#{DabinMirror.kind_name(DabinMirror.opt[:shape])}): 벽에 그려 둔 네모(세로 면)에 마우스를 올리고 클릭하면 그 크기대로 만들어집니다."
    end

    # 설정창에서 모양·두께를 바꿨을 때
    def changed
      help
      Sketchup.active_model.active_view.invalidate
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

    def onCancel(_reason, view)
      @fr = nil
      view.invalidate
    end

    # 마우스 아래의 세로 면 → 그 면을 감싸는 네모 (왼쪽 아래 구석 · 가로 방향 · 나오는 방향 · 가로 · 세로)
    def locate(view, x, y)
      @fr = nil; @msg = nil; @face = nil
      @ip.pick(view, x, y)
      return unless @ip.valid?
      f = @ip.face
      return unless f
      tr = @ip.transformation
      n = f.normal.transform(tr)
      return if n.length.to_f < 1.0e-9
      n.normalize!
      if n.z.abs > 0.05
        @msg = '세로로 선 면(벽에 그린 네모)에 올려 주세요.'
        return
      end
      # 벽(묶음) 위에 따로 그려 둔 네모는 벽 면과 같은 자리에 겹쳐 있어서 마우스가 벽 면을 먼저 잡는 일이 있다
      # → 마우스 아래에 겹쳐 있는 같은 평면의 면을 모두 보고, 그 가운데 가장 작은 면(그려 둔 네모)을 쓴다
      begin
        p0 = @ip.position
        ph = view.pick_helper
        ph.do_pick(x, y)
        best = [f, tr, f.area(tr)]
        ph.count.times do |i|
          e = ph.leaf_at(i)
          next unless e.is_a?(Sketchup::Face) && e.valid?
          t = ph.transformation_at(i)
          nn = e.normal.transform(t)
          next if nn.length.to_f < 1.0e-9 || !nn.parallel?(n)
          next if ((e.vertices[0].position.transform(t) - p0) % n).abs > 3.0 * MM
          a = e.area(t)
          next if a < (MIN * MM)**2 * 0.98
          best = [e, t, a] if a < best[2] - 1.0e-6
        end
        f = best[0]; tr = best[1]
      rescue StandardError => e
        DabinMirror.log("겹친 면 찾기 오류: #{e.class}: #{e.message}")
      end
      n = Geom::Vector3d.new(n.x, n.y, 0); n.normalize!
      n.reverse! if n % view.camera.direction > 0          # 보는 사람 쪽으로 나온다
      right = Geom::Vector3d.new(0, 0, 1).cross(n)
      ps = f.outer_loop.vertices.map { |v| v.position.transform(tr) }
      us = ps.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % right }
      zs = ps.map { |q| q.z.to_f }
      w = (us.max - us.min) / MM; h = (zs.max - zs.min) / MM
      if w < MIN || h < MIN
        @msg = "네모가 너무 작습니다 (#{w.round} × #{h.round}). 가로·세로 #{MIN.round} 이상이어야 합니다."
        return
      end
      base = ps[0]
      bu = Geom::Vector3d.new(base.x, base.y, base.z) % right
      du = us.min - bu
      o = Geom::Point3d.new(base.x + right.x * du, base.y + right.y * du, zs.min)
      @fr = { o: o, right: right, out: n, w: w, h: h }
      @face = f
    end

    def onMouseMove(_flags, x, y, view)
      @lx = x; @ly = y
      locate(view, x, y)
      view.invalidate
    end

    def point(u, v, d)
      Geom::Point3d.new(@fr[:o].x + @fr[:right].x * u * MM + @fr[:out].x * d * MM,
                        @fr[:o].y + @fr[:right].y * u * MM + @fr[:out].y * d * MM,
                        @fr[:o].z + v * MM)
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @fr
        bb.add(point(0, 0, 0))
        bb.add(point(@fr[:w], @fr[:h], DabinMirror.opt[:t] + 20))
      end
      bb
    end

    def draw(view)
      o = DabinMirror.opt
      if @fr
        pts = Shapes.outline(o[:shape], @fr[:w], @fr[:h])
        view.line_stipple = ''
        view.drawing_color = Sketchup::Color.new(30, 90, 200)
        view.line_width = 3
        view.draw(GL_LINE_LOOP, pts.map { |u, v| point(u, v, o[:t]) })          # 거울 앞면
        view.line_width = 1
        view.draw(GL_LINE_LOOP, [[0, 0], [@fr[:w], 0], [@fr[:w], @fr[:h]], [0, @fr[:h]]].map { |u, v| point(u, v, 0.5) })          # 그려 둔 네모
      end
      return unless @lx
      txt = if @fr then "#{DabinMirror.label(@fr[:w], @fr[:h], o)} · 클릭 = 만들기"
            elsif @msg then @msg
            else '거울: 벽에 그린 네모에 마우스를 올리세요'
            end
      view.draw_text(Geom::Point3d.new(@lx + 44, @ly + 40, 0), txt)          # 커서와 떨어뜨려 쓴다 (커서·치수를 가리지 않게)
    rescue StandardError => e
      DabinMirror.log("미리보기 오류: #{e.class}: #{e.message}")
    end

    # 만든 뒤 지울 선: 그려 둔 네모의 선 가운데, 옆에 다른 면이 없거나 같은 벽 면(한 평면)만 붙어 있는 선.
    #   따로 그려 둔 네모는 통째로 없어지고, 벽 면 위에 그린 네모는 선이 지워지면서 벽 면과 다시 하나가 된다.
    #   벽의 진짜 모서리(옆에 다른 방향의 면이 붙은 선)는 건드리지 않는다 → 벽 면 전체를 눌렀을 때는 아무것도 지워지지 않는다
    def guide_edges(f)
      return [] unless f && f.valid? && f.loops.size == 1          # 구멍이 있는 면은 그려 둔 네모가 아니다
      return f.edges if f.edges.all? { |e| e.faces.size == 1 } && f.vertices.all? { |v| v.edges.all? { |e| f.edges.include?(e) } }          # 따로 그려 둔 네모
      pl = f.plane
      n = f.normal
      f.edges.select do |e|
        others = e.faces - [f]
        !others.empty? && others.all? { |o| o.normal.parallel?(n) && o.vertices.all? { |v| v.position.distance_to_plane(pl).abs < 0.01 * MM } }
      end
    rescue StandardError
      []
    end

    def onLButtonDown(_flags, x, y, view)
      locate(view, x, y)
      unless @fr
        UI.beep
        Sketchup.status_text = @msg || '거울: 벽에 그려 둔 네모(세로 면)에 마우스를 올린 뒤 클릭하세요.'
        return
      end
      model = view.model
      fr = @fr; f = @face; o = DabinMirror.opt
      model.start_operation('거울', true)
      begin
        grp = Builder.build(model, fr, fr[:w], fr[:h], o)
        if f && f.valid?          # 뒤에 남는 그려 둔 네모를 지운다
          ge = guide_edges(f)
          f.parent.entities.erase_entities(ge) unless ge.empty?
        end
        model.commit_operation
        DabinMirror.log("넣기: #{DabinMirror.label(fr[:w], fr[:h], o)} | 면 #{grp.entities.grep(Sketchup::Face).size}")
      rescue StandardError => e
        model.abort_operation
        DabinMirror.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.beep
        Sketchup.status_text = "거울: 만들지 못했습니다 — #{e.message}"
      end
      @fr = nil
      view.invalidate
    end
  end

  module Panel
    SHORT = { 'rect' => '직각', 'arch' => '아치', 'wave' => '물결', 'pebble' => '조약돌', 'cloud' => '구름' }.freeze unless defined?(SHORT)

    def self.thumb(shape)
      w = 50.0; h = 70.0
      pts = Shapes.outline(shape, w, h).map { |u, v| "#{(u + 5).round(1)},#{(h - v + 5).round(1)}" }.join(' ')
      %(<svg viewBox="0 0 60 80" width="60" height="80"><defs><linearGradient id="g#{shape}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#eef5f9"/><stop offset="1" stop-color="#b9cdd8"/></linearGradient></defs><polygon points="#{pts}" fill="url(#g#{shape})" stroke="#7d9aa8" stroke-width="1.4" stroke-linejoin="round"/></svg>)
    end

    def self.icon_data
      f = File.join(File.dirname(__FILE__), 'icon.png')
      File.exist?(f) ? "data:image/png;base64,#{[File.binread(f)].pack('m0')}" : ''
    rescue StandardError
      ''
    end

    def self.html
      o = DabinMirror.opt
      btns = Shapes::NAMES.keys.map do |k|
        tag = %w[rect arch].include?(k) ? '' : '<i>비정형</i>'
        %(<button class="s" data-k="#{k}"><em></em>#{thumb(k)}<span>#{tag}#{SHORT[k]}</span></button>)
      end.join
      <<-HTML
<!doctype html><html><head><meta charset="utf-8"><style>
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;font:13px 'Malgun Gothic','Apple SD Gothic Neo',sans-serif;color:#18202b;background:#eef1f5;user-select:none;overflow:hidden;display:flex;flex-direction:column}
.hd{display:flex;align-items:center;gap:10px;padding:12px 14px;background:linear-gradient(135deg,#1b4fb4,#2a6be0);color:#fff}
.hd img{width:30px;height:30px;border-radius:8px;box-shadow:0 1px 4px rgba(0,0,0,.25)}
.hd b{font-size:15px;letter-spacing:-.2px}
.hd small{display:block;font-size:11px;opacity:.82;margin-top:1px}
.bd{flex:1;padding:14px;display:flex;flex-direction:column;gap:12px;min-height:0}
.cd{background:#fff;border-radius:14px;padding:12px;box-shadow:0 1px 2px rgba(20,30,50,.06),0 4px 14px rgba(20,30,50,.05)}
.lb{font-size:11px;font-weight:700;color:#6a7686;letter-spacing:.4px;margin:0 0 9px 2px}
.g{display:grid;grid-template-columns:repeat(5,1fr);gap:7px}
.s{position:relative;background:#f6f8fb;border:1.5px solid #e1e6ee;border-radius:11px;padding:7px 2px 6px;cursor:pointer;display:flex;flex-direction:column;align-items:center;gap:3px;font:12px 'Malgun Gothic',sans-serif;color:#2a3442;transition:border-color .12s,background .12s,transform .08s}
.s svg{width:100%;height:auto;max-width:46px}
.s:hover{border-color:#9db9ee;background:#fff}
.s:active{transform:scale(.97)}
.s span{white-space:nowrap;font-weight:600;line-height:1.25;text-align:center}
.s i{display:block;font-style:normal;font-size:9.5px;font-weight:400;color:#8a95a5}
.s em{position:absolute;top:5px;right:5px;width:14px;height:14px;border-radius:50%;background:#1e5ac8;display:none}
.s em:after{content:'';position:absolute;left:4.2px;top:2.2px;width:3.6px;height:6.4px;border:solid #fff;border-width:0 1.8px 1.8px 0;transform:rotate(45deg)}
.s.on{border-color:#1e5ac8;background:#edf3ff;box-shadow:0 0 0 3px rgba(30,90,200,.13)}
.s.on em{display:block}
.row{display:flex;align-items:center;justify-content:space-between}
.row b{font-size:13px}
.st{display:flex;align-items:center;background:#f1f4f8;border-radius:10px;padding:3px}
.st button{width:30px;height:28px;border:0;border-radius:8px;background:#fff;font:700 15px 'Malgun Gothic',sans-serif;color:#1e5ac8;cursor:pointer;box-shadow:0 1px 2px rgba(20,30,50,.12)}
.st button:active{background:#e4ecfb}
.st input{width:46px;border:0;background:transparent;font:700 14px 'Malgun Gothic',sans-serif;text-align:center;color:#18202b;outline:none;-moz-appearance:textfield}
.st input::-webkit-outer-spin-button,.st input::-webkit-inner-spin-button{-webkit-appearance:none;margin:0}
.st u{text-decoration:none;font-size:12px;color:#6a7686;margin:0 8px 0 0}
.tip{margin-top:auto;display:flex;gap:9px;align-items:flex-start;background:#e3ebf9;border-radius:12px;padding:10px 12px;color:#2c4577;font-size:12px;line-height:1.55}
.tip s{flex:none;text-decoration:none;width:18px;height:18px;border-radius:50%;background:#1e5ac8;color:#fff;font:700 11px/18px 'Malgun Gothic',sans-serif;text-align:center;margin-top:1px}
</style></head><body>
<div class="hd"><img src="#{icon_data}" alt=""><div><b>거울</b><small>벽에 그린 네모를 거울로</small></div></div>
<div class="bd">
<div class="cd"><div class="lb">모양</div><div class="g">#{btns}</div></div>
<div class="cd row"><b>두께</b><div class="st"><button id="mi">−</button><input id="t" type="number" min="2" max="50" step="1" value="#{o[:t] == o[:t].round ? o[:t].round : o[:t]}"><u>mm</u><button id="pl">+</button></div></div>
<div class="tip"><s>i</s><div>벽에 네모를 그려 두고, 그 네모에 마우스를 올려 클릭하면 그 크기에 꽉 차는 거울이 만들어집니다.</div></div>
</div>
<script>
var cur=#{o[:shape].to_json},T=document.getElementById('t');
function mark(){var b=document.querySelectorAll('.s');for(var i=0;i<b.length;i++)b[i].className='s'+(b[i].getAttribute('data-k')==cur?' on':'');}
function val(){var t=parseFloat(T.value);if(!(t>=2&&t<=50))t=8;return t;}
function send(){var t=val();T.value=t;if(window.sketchup)sketchup.set(cur,t);}
var b=document.querySelectorAll('.s');for(var i=0;i<b.length;i++)b[i].onclick=function(){cur=this.getAttribute('data-k');mark();send();};
T.onchange=send;
document.getElementById('mi').onclick=function(){T.value=Math.max(2,val()-1);send();};
document.getElementById('pl').onclick=function(){T.value=Math.min(50,val()+1);send();};
mark();
</script></body></html>
      HTML
    end

    def self.close
      d = @dlg
      @dlg = nil
      d.close if d && d.visible?
    rescue StandardError
      nil
    end

    # 창에서 값을 바꿨을 때: 넣는 중이면 미리보기만 새로, 스페이스로 나가 있었으면 바로 다시 넣는 상태로
    def self.touch
      t = DabinMirror.tool
      if t
        t.changed
      else
        Sketchup.active_model.select_tool(Tool.new)
      end
    rescue StandardError => e
      DabinMirror.log("설정 바꾸기 오류: #{e.class}: #{e.message}")
    end

    def self.show
      if @dlg && @dlg.visible?          # 이미 떠 있으면 그대로 쓴다 (닫았다 다시 띄우면 깜빡인다)
        @dlg.bring_to_front
        return
      end
      dlg = UI::HtmlDialog.new(dialog_title: '거울', preferences_key: 'DabinMirror2', width: 400, height: 460, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
      dlg.set_size(400, 460)
      dlg.add_action_callback('set') do |_c, shape, thick|
        Sketchup.write_default(DICT, 'shape', shape.to_s) if Shapes::NAMES.key?(shape.to_s)
        t = thick.to_f
        Sketchup.write_default(DICT, 'thick', t) if t >= 2.0 && t <= 50.0
        touch
      end
      dlg.set_html(html)
      dlg.set_on_closed do
        if @dlg == dlg          # 사용자가 창을 닫으면 넣기도 끝낸다
          @dlg = nil
          Sketchup.active_model.select_tool(nil) if DabinMirror.tool
        end
      end
      @dlg = dlg
      dlg.show
    end
  end

  def self.start
    Panel.show
    Sketchup.active_model.select_tool(Tool.new)
  rescue StandardError => e
    log("시작 오류: #{e.class}: #{e.message}")
    UI.messagebox("거울 도구를 열지 못했습니다.\n#{e.message}")
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('거울')
    cmd = UI::Command.new('거울') { DabinMirror.start }
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '거울 (직각 · 아치 · 비정형)'
    cmd.status_bar_text = '벽에 그려 둔 네모를 클릭하면 그 크기대로 거울(직각 · 아치 · 비정형)을 만듭니다.'
    menu.add_item(cmd)
    tb = UI::Toolbar.new('거울')
    tb.add_item(cmd)
    # 처음 설치한 때에만 띄운다. 그 뒤로는 지난번 상태를 되살리기만 한다 (붙여 둔 자리가 유지되게)
    tb.get_last_state == TB_NEVER_SHOWN ? tb.show : tb.restore
  end
end

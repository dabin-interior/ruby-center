# encoding: UTF-8
# 다빈 가구 (DabinFurniture) - 첫 버전: 상부장
#   디자인을 하나씩 만드는 게 아니라, 통·문·옆 마감(EP)·몰딩·목대·선반을 칸마다 골라 조합한다.
#   넣는 법: 설정창에서 고르고 확인 → 벽에서 시작점(상부장 아래 한쪽 끝) 클릭 → 가로 끝 클릭(또는 숫자 입력)
require 'sketchup.rb'
require 'base64'
require File.join(File.dirname(__FILE__), 'parts.rb')

module DabinFurniture
  DICT = 'DabinFurniture' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)
  TAG = '가구' unless defined?(TAG)

  # 묶음을 더블클릭해 열어 둔 상태에서도 스케치업은 그 안의 좌표·자리를 모두 모델 기준으로 주고받는다 (시험으로 확인).
  # 그래서 가구를 놓거나 읽을 때 열린 묶음의 변환을 따로 곱하면 그만큼 엉뚱한 자리로 간다 → 항상 그대로 쓴다.
  def self.et
    @ident ||= Geom::Transformation.new
  end

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  # 설정: [이름, 기본값, 최소, 최대]
  def self.fields
    { 'h' => ['높이', 700.0, 200.0, 1500.0], 'd' => ['깊이 (문 포함)', 320.0, 150.0, 800.0],
      't' => ['통 판 두께', 18.0, 9.0, 30.0], 'door_t' => ['문 두께', 18.0, 9.0, 30.0],
      'gap' => ['문 사이 틈', 4.0, 0.0, 20.0], 'doors' => ['문 짝수 (0 = 자동)', 0.0, 0.0, 12.0],
      'drop' => ['문 아래 내림', 0.0, 0.0, 100.0], 'ep_t' => ['EP 두께', 18.0, 9.0, 40.0],
      'mh' => ['몰딩 높이', 60.0, 10.0, 400.0], 'fl' => ['목대 왼쪽', 0.0, 0.0, 400.0], 'fr' => ['목대 오른쪽', 0.0, 0.0, 400.0],
      'shelves' => ['선반 단수', 1.0, 0.0, 8.0] }
  end

  def self.get(key)
    f = fields[key]
    v = Sketchup.read_default(DICT, key, f[1]).to_f
    v >= f[2] && v <= f[3] ? v : f[1]
  end

  def self.choice(key, list, default)
    v = Sketchup.read_default(DICT, key, default).to_s
    list.include?(v) ? v : default
  end

  def self.ep_mode
    choice('ep_mode', %w[show cover none], 'cover')
  end

  def self.mould
    choice('mould', %w[none in surround], 'none')
  end

  # 후드: 'none' 없음 / 'hide600' 하이드 600 / 'hide900' 하이드 900
  def self.hood
    choice('hood', %w[none hide600 hide900], 'none')
  end

  def self.flag(key, default)
    Sketchup.read_default(DICT, key, default ? 1 : 0).to_i == 1
  end

  def self.opts
    o = {}
    fields.each_key { |k| o[k.to_sym] = get(k) }
    o[:ep_mode] = ep_mode
    o[:mould] = mould
    o[:ep_l] = flag('ep_l', false)
    o[:ep_r] = flag('ep_r', false)
    o[:hood] = hood == 'none' ? 'none' : 'hide'
    o[:hood_w] = hood == 'hide900' ? 900.0 : 600.0
    o[:hood_k] = -1                        # 후드 자리 = 후드 왼쪽에 오는 문 짝수. -1 = 가운데. 박스 도구에서 ↑↓ 키나 클릭으로 정한다
    o
  end

  EP_NAMES = { 'show' => 'EP 보임', 'cover' => '문이 EP 덮음', 'none' => 'EP 없음' }.freeze unless defined?(EP_NAMES)
  MOULD_NAMES = { 'none' => '무몰딩', 'in' => '속몰딩', 'surround' => '서라운딩' }.freeze unless defined?(MOULD_NAMES)
  remove_const(:COLORS) if const_defined?(:COLORS) && !defined?(COLORS6)
  remove_const(:MAT_NAMES) if const_defined?(:MAT_NAMES) && !defined?(COLORS6)
  # 기본색 (밝게). OLD_COLORS = 예전 기본색: 모델에 이미 있는 재질이 그 색 그대로면 새 색으로 바꿔 준다
  COLORS = { body: [250, 250, 248], back: [243, 243, 240], shelf: [250, 250, 248], door: [240, 239, 235],
             ep: [240, 239, 235], mould: [240, 239, 235], filler: [240, 239, 235], hood: [203, 206, 211], hood_dark: [70, 74, 82], hood_light: [255, 244, 214] }.freeze unless defined?(COLORS6)
  OLD_COLORS = { body: [246, 246, 243], back: [236, 236, 232], shelf: [246, 246, 243], door: [232, 233, 230], ep: [232, 233, 230], mould: [232, 233, 230], filler: [232, 233, 230] }.freeze unless defined?(OLD_COLORS)
  COLORS6 = true unless defined?(COLORS6)
  MAT_NAMES = { body: '통', back: '뒷판', shelf: '선반', door: '문', ep: 'EP', mould: '몰딩', filler: '목대', hood: '후드', hood_dark: '후드 필터', hood_light: '후드 조명' }.freeze unless defined?(MAT_NAMES)

  def self.label(w = nil, o = opts)
    "상부장 #{w ? "#{w.round}×" : ''}#{o[:h].round}×#{o[:d].round} · #{MOULD_NAMES[o[:mould]]} · #{EP_NAMES[o[:ep_mode]]}#{o[:hood] == 'hide' ? " · 하이드 후드 #{o[:hood_w].round}" : ''}"
  end

  # ---------------------------------------------------------------
  # 만들기
  # ---------------------------------------------------------------
  module Builder
    def self.mat(model, kind)
      name = "다빈_가구_#{DabinFurniture::MAT_NAMES[kind]}"
      m = model.materials[name]
      if m.nil?
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(*DabinFurniture::COLORS[kind])
      elsif DabinFurniture::OLD_COLORS[kind] && m.texture.nil? && m.color.to_a[0, 3] == DabinFurniture::OLD_COLORS[kind]
        m.color = Sketchup::Color.new(*DabinFurniture::COLORS[kind])        # 예전 기본색 그대로면 밝은 색으로
      end
      m
    end

    # 부재 하나 = 상자 하나 (자기 그룹). 좌표는 가구 기준: x 오른쪽, y = -벽에서 나온 거리, z 위
    EDGE_R = 1.5 unless const_defined?(:EDGE_R)       # 문·EP·서랍 앞판의 앞쪽 모서리 굴림 (제로조인트 엣지처럼 이음선 없이 둥글게)

    # 앞면 네 모서리를 둥글게 굴린 판. 뒤쪽 모서리는 안 보이므로 직각 그대로. 둥근 면의 선은 모두 숨긴다
    def self.box_r(ents, part, m, r = EDGE_R)
      name, _kind, x0, x1, d0, d1, z0, z1 = part
      g = ents.add_group
      pt = lambda { |x, d, z| Geom::Point3d.new(x * MM, -d * MM, z * MM) }
      ring = lambda { |ins, d| [pt.call(x0 + ins, d, z0 + ins), pt.call(x1 - ins, d, z0 + ins), pt.call(x1 - ins, d, z1 - ins), pt.call(x0 + ins, d, z1 - ins)] }
      rings = [ring.call(0.0, d0)]
      0.upto(4) { |i| t = Math::PI / 2.0 * i / 4.0; rings << ring.call(r * (1.0 - Math.cos(t)), d1 - r + r * Math.sin(t)) }
      mesh = Geom::PolygonMesh.new
      mesh.add_polygon(rings[0].reverse)
      (rings.size - 1).times { |k| 4.times { |i| j = (i + 1) % 4; mesh.add_polygon(rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]) } }
      mesh.add_polygon(rings[-1])
      g.entities.add_faces_from_mesh(mesh, 0, nil, nil)
      lim = (d1 - r - 0.01) * MM
      g.entities.grep(Sketchup::Edge).each do |ed|
        a = ed.start.position; b = ed.end.position
        next unless -a.y > lim && -b.y > lim                       # 굴린 구간(앞쪽 r) 안의 선만
        base = (d1 - r) * MM
        next if (-a.y - base).abs < 1e-5 && (-b.y - base).abs < 1e-5   # 굴림이 시작되는 테두리 한 줄은 남긴다 (문 윤곽선이 사라지지 않게)
        ed.soft = true; ed.smooth = true
      end
      g.material = m
      g.name = name
      g
    rescue StandardError => er
      DabinFurniture.log("둥근 모서리 판 오류(#{name}): #{er.class}: #{er.message}")
      g.erase! if g && g.valid?
      box(ents, part, m, true)
    end

    def self.box(ents, part, m, plain = false)
      # 끝 라운드: 둥근 표시가 있는 부재는 상자 대신 그쪽 앞 모서리를 둥글린 모양으로 만든다 (EP 기둥 · 그 선을 따라가는 판)
      if DabinFurniture.respond_to?(:round_part?) && DabinFurniture.round_part?(part)
        rg = DabinFurniture.round_box(ents, part, m)
        return rg if rg
      end
      name, _kind, x0, x1, d0, d1, z0, z1 = part
      # 모서리 굴림(제로조인트 엣지)은 뺐다: 굴린 판은 밀기/끌기가 안 돼서, 모든 판을 그냥 네모 상자로 만든다
      if false && !plain && %i[door ep].include?(_kind) && x1 - x0 > EDGE_R * 2 + 3.0 && z1 - z0 > EDGE_R * 2 + 3.0 && d1 - d0 > EDGE_R + 3.0
        return box_r(ents, part, m)
      end
      g = ents.add_group
      xy = [[x0, -d1], [x1, -d1], [x1, -d0], [x0, -d0]]
      el = part[8].is_a?(Hash) ? part[8][:ell] : nil
      if el.is_a?(Array) && el.size == 4 && el[3] > d1 + 1.0 && el[1] - el[0] > 1.0      # ㄱ자 한 장: 네모의 앞날에서 한쪽 끝이 더 앞으로 뻗은 판 (이음선 없이 한 덩어리)
        ea, eb, _e0, e1 = el.map(&:to_f)
        xy = if (ea - x0).abs < (eb - x1).abs then [[x0, -e1], [eb, -e1], [eb, -d1], [x1, -d1], [x1, -d0], [x0, -d0]]      # 왼쪽 끝이 앞으로 뻗는다
             else [[ea, -e1], [x1, -e1], [x1, -d0], [x0, -d0], [x0, -d1], [ea, -d1]]                                     # 오른쪽 끝이 앞으로 뻗는다
             end
      end
      pts = xy.map { |x, y| Geom::Point3d.new(x * MM, y * MM, z0 * MM) }
      f = g.entities.add_face(pts)
      f.reverse! if f.normal.z < 0
      f.pushpull((z1 - z0) * MM)
      g.material = m
      g.name = name
      g
    end

    # frame = { origin: 왼쪽 아래 벽쪽 모서리, right: 앞에서 볼 때 오른쪽, out: 벽에서 방 쪽 }
    def self.build(model, frame, w, o = DabinFurniture.opts)
      parts = Parts.upper(o, w)
      raise '이 크기로는 만들 수 없습니다. 가로나 높이가 너무 작습니다.' if parts.empty?
      g = model.active_entities.add_group
      # 문·EP·몰딩은 부재에 색을 넣지 않고 가구 그룹의 색을 따르게 한다 → 그룹을 페인트통으로 한 번 클릭하면 겉면이 한꺼번에 칠해진다
      parts.each { |pt| box(g.entities, pt, %i[door ep mould].include?(pt[1]) ? nil : mat(model, pt[1])) }
      g.material = mat(model, :door)
      back = frame[:out].reverse
      tr = Geom::Transformation.axes(frame[:origin], frame[:right], back, Z_AXIS)
      g.transformation = DabinFurniture.et.inverse * tr
      g.name = DabinFurniture.label(w, o)
      g.set_attribute(DICT, 'kind', 'upper')
      g.set_attribute(DICT, 'w', w)
      o.each { |k, v| g.set_attribute(DICT, "o_#{k}", v) }
      g.layer = model.layers[TAG] || model.layers.add(TAG)
      [g, parts]
    end
  end

  # 문 열기/닫기 기능은 뺐다. 스케치업을 다시 켜기 전까지 남아 있는 옛 버튼이 눌려도 오류가 나지 않게 이름만 남긴다
  module Doors
    def self.toggle
      UI.messagebox('문 열기/닫기 기능은 뺐습니다. 스케치업을 다시 켜면 이 버튼도 사라집니다.')
    end
  end

  def self.door_tool
    Doors.toggle
  end

  # ---------------------------------------------------------------
  # 미리보기: 부재마다 앞면을 그린다. 문은 파란 면, 몰딩·목대는 주황, EP는 보라, 통은 회색 선 — 어디가 무엇인지 구분되게
  #   plan = { origin:, right:, out:, w: }
  # ---------------------------------------------------------------
  module Preview
    def self.world(plan, x, d, z)
      plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], d * MM).offset(Z_AXIS, z * MM)
    end

    def self.draw(view, plan, o)
      parts = Parts.upper(o, plan[:w])
      if parts.empty?
        sc = view.screen_coords(plan[:origin])
        view.draw_text(Geom::Point3d.new(sc.x + 12, sc.y - 20, 0), '이 크기로는 만들 수 없습니다 (가로·높이·깊이가 너무 작음)')
        return 0
      end
      styles = { door: [[40, 110, 230, 80], [30, 90, 200], 2], mould: [[240, 120, 20, 100], [220, 100, 10], 2],
                 filler: [[240, 120, 20, 100], [220, 100, 10], 2], ep: [[120, 90, 200, 90], [100, 70, 180], 2],
                 hood: [[90, 100, 115, 150], [50, 58, 70], 2] }
      view.line_stipple = ''
      doors = 0
      dw = nil
      parts.each do |_n, kind, x0, x1, d0, d1, z0, z1|
        st = styles[kind]
        next if kind == :hood_dark || kind == :hood_light
        if kind == :door
          doors += 1
          dw ||= x1 - x0
          # 문짝마다 가운데에 폭을 적는다
          sc = view.screen_coords(world(plan, (x0 + x1) / 2.0, d1, (z0 + z1) / 2.0))
          begin
            view.draw_text(Geom::Point3d.new(sc.x - 14, sc.y - 8, 0), (x1 - x0).round(1).to_s.sub(/\.0$/, ''), color: Sketchup::Color.new(20, 60, 150), size: 12, bold: true)
          rescue StandardError
            nil
          end
        end
        if st
          front = [[x0, z0], [x1, z0], [x1, z1], [x0, z1]].map { |x, z| world(plan, x, d1, z) }
          view.drawing_color = Sketchup::Color.new(*st[0])
          view.draw(GL_POLYGON, front)
          view.line_width = st[2]
          view.drawing_color = Sketchup::Color.new(*st[1])
          view.draw(GL_LINE_LOOP, front)
        elsif kind == :body
          view.line_width = 1
          view.drawing_color = Sketchup::Color.new(110, 120, 135)
          view.draw(GL_LINE_LOOP, [[x0, d0], [x1, d0], [x1, d1], [x0, d1]].map { |x, d| world(plan, x, d, z0) })
          view.draw(GL_LINE_LOOP, [[x0, d0], [x1, d0], [x1, d1], [x0, d1]].map { |x, d| world(plan, x, d, z1) })
        end
      end
      hb = parts.find { |q| q[0] == '후드 본체' }
      if hb
        sc = view.screen_coords(world(plan, (hb[2] + hb[3]) / 2.0, o[:d], 60.0))
        begin
          view.draw_text(Geom::Point3d.new(sc.x - 46, sc.y - 8, 0), "후드 #{o[:hood_w].round} (↑ ↓ 로 옮기기)", color: Sketchup::Color.new(40, 46, 58), size: 12, bold: true)
        rescue StandardError
          nil
        end
      end
      view.line_width = 3
      view.drawing_color = Sketchup::Color.new(215, 50, 40)
      a = world(plan, 0, 0, -o[:drop]); b = world(plan, plan[:w], 0, -o[:drop])
      view.draw(GL_LINES, [a, b])
      sc = view.screen_coords(Geom.linear_combination(0.5, a, 0.5, b))
      txt = "가로 #{plan[:w].round} · 문 #{doors}짝 · 한 짝 폭 #{dw ? dw.round(1).to_s.sub(/\.0$/, '') : '-'} · 틈 #{o[:gap].round(1).to_s.sub(/\.0$/, '')}"
      begin
        view.draw_text(Geom::Point3d.new(sc.x - 90, sc.y + 8, 0), txt, color: Sketchup::Color.new(215, 50, 40), size: 13, bold: true)
      rescue StandardError
        view.draw_text(Geom::Point3d.new(sc.x - 90, sc.y + 8, 0), txt)
      end
      doors
    end
  end

  # ---------------------------------------------------------------
  # 도구: 네모 박스를 가구로 바꾸기
  #   1) 박스의 앞면(문이 달릴 면)을 클릭 → 설정창이 뜨고, 그 박스 자리에 미리보기가 생긴다
  #   2) 설정을 바꿀 때마다 미리보기가 따라 바뀐다. ← → 방향키 = 문 짝수 줄이기/늘리기 (가로를 똑같이 나눈다)
  #   3) 설정창의 만들기(또는 Enter) → 박스가 가구로 바뀐다
  # ---------------------------------------------------------------
  class BoxTool
    @@cursor = nil unless defined?(@@cursor)

    # box 를 주면 (탭을 바꿨을 때) 그 박스를 바로 지금 탭의 가구로 보여 준다
    def initialize(box = nil)
      @pre = box
    end

    def activate
      @box = nil
      @hover = nil
      @gone = false
      # 도어 탭(창고장 도어 · 페이크 도어)은 박스를 고르지 않는다: 샤시·중문처럼 꼭짓점 두 번 클릭 도구로 바로 넘긴다
      if Hub.mode == 'door' && defined?(Door::PickTool)
        @gone = true
        @pre = nil
        UI.start_timer(0, false) { Sketchup.active_model.select_tool(Door::PickTool.new(Door.kind)) }
        return
      end
      Hub.enter(self)
      help
      pre = @pre
      @pre = nil
      if pre
        route(pre, Sketchup.active_model.active_view, true)
      else
        Hub.idle           # 가구 버튼을 누르면 지금 탭의 설정창이 바로 뜬다
      end
    end

    # 고른 박스를 지금 탭(상부장·하부장·키큰장)의 가구로 넘긴다
    def route(box, view, later = false)
      mode = Hub.mode
      box = box.reject { |k, _| k == :hovtop } if box.is_a?(Hash) && box[:hovtop]      # (가리킬 때의 윗면 표시는 화면용 — 가구로 넘기지 않는다)
      # 윗면 모양으로 읽은 박스를 든 채 하부장 · 아일랜드 탭을 누른 경우: 예전 창이 아니라 박스 윗면을 눌렀을 때와 같은 화면(단계 화면 · 도안)으로 연다
      if %w[lower island].include?(mode) && box.is_a?(Hash) && box[:poly2] && !box[:pendleg] && !box[:edit]
        Sketchup.write_default(DICT, 'plan_from', mode)
        Sketchup.write_default(DICT, 'hub_tab', 'plan')
        mode = 'plan'
      end
      # 아일랜드 탭에서 네모 박스의 윗면을 눌렀다: 아일랜드 단계 화면(istep.rb)으로 연다 (단이 진 모양 · 만들어 둔 것 고치기는 예전 화면 그대로)
      if (Hub.mode == 'island' || (Hub.mode == 'plan' && Hub.plan_home == 'island')) && box.is_a?(Hash) && (box[:poly2] || box[:edit]) && defined?(IStep) && IStep.respond_to?(:tool_for) && (ist = IStep.tool_for(box))
        Sketchup.write_default(DICT, 'hub_tab', 'island')
        go = lambda { Sketchup.active_model.select_tool(ist) }
        later ? UI.start_timer(0, false) { go.call } : go.call
        return
      end
      if mode == 'door' && defined?(Door::Tool)       # 도어 탭 (창고장 도어 · 페이크 도어)
        go = lambda { Sketchup.active_model.select_tool(Door::Tool.new(box, Door.kind)) }
        later ? UI.start_timer(0, false) { go.call } : go.call
        return
      end
      if mode == 'plan' && defined?(Plan::Tool)        # 도안 탭: 위에서 본 모양으로 구역을 나눈다
        go = lambda { Sketchup.active_model.select_tool(defined?(LStep) && LStep.respond_to?(:tool_for) ? LStep.tool_for(box) : Plan::Tool.new(box)) }      # 하부장의 일자·ㄱ자·ㄷ자 박스는 단계 화면(lstep.rb), 그 밖은 예전 도안 화면
        later ? UI.start_timer(0, false) { go.call } : go.call
        return
      end
      # 주방 키큰장: 단계 화면(tstep.rb)으로 연다 (계산 · 만들기는 키큰장 그대로)
      if mode == 'tall' && defined?(TStep) && TStep.respond_to?(:tool_for) && (tst = TStep.tool_for(box))
        go = lambda { Sketchup.active_model.select_tool(tst) }
        later ? UI.start_timer(0, false) { go.call } : go.call
        return
      end
      if mode == 'lower' || mode == 'island' || mode == 'tall' || mode == 'closet' || mode == 'vanity' || mode == 'shoe' || (mode == 'upper' && defined?(Upper::Tool))
        go = lambda { Sketchup.active_model.select_tool(mode == 'lower' || mode == 'island' ? Lower::Tool.new(box) : (mode == 'vanity' ? Closet::VTool.new(box) : mode == 'shoe' ? Closet::STool.new(box) : mode == 'closet' ? Closet::Tool.new(box) : (mode == 'upper' ? Upper::Tool.new(box) : Tall::Tool.new(box)))) }
        later ? UI.start_timer(0, false) { go.call } : go.call
        return
      end
      @box = box
      @hover = nil
      @hood_k = nil
      @view = view
      Hub.box = box
      Hub.close_all
      Panel.show(self, box[:plan][:w], box[:h], box[:d])
      help
      view.invalidate
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        File.exist?(ic) ? UI.create_cursor(ic, 1, 1) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    def deactivate(view)
      @gone = true
      DabinFurniture.log('박스 고르기: 도구 꺼짐')
      Hub.close_all unless Hub.ghost_up?      # 예시 설정창은 그대로 둔다 (닫았다 다시 띄우면 깜빡인다)
      Hub.leave(self)        # 선택 도구 등으로 나간 것이면 설정창을 다시 띄워 둔다
      view.invalidate
    end

    def resume(view)
      help
      view.invalidate
    end

    def help
      Sketchup.status_text = if @box
                               "상부장: 설정창에서 고르면 박스에 미리보기가 바뀝니다. | ← → = 문 짝수 (지금 #{@doors || '-'}짝) | ↑ ↓ = 후드 자리 옮기기 | Enter = 만들기 | Esc = 취소"
                             else
                               '가구: 설정창 위의 탭(상부장 · 하부장 · 주방 키큰장)을 고르고, 가구로 바꿀 네모 박스의 앞면(문이 달릴 면)을 클릭하세요.'
                             end
    end

    # 지금 설정 + 박스에서 읽은 높이·깊이
    def opts
      o = DabinFurniture.opts
      return o unless @box
      o[:h] = @box[:h]                    # 높이·깊이는 박스 크기 그대로 (문 내림은 박스 아래로 더 내려간다)
      o[:d] = @box[:d]
      o[:hood_k] = @hood_k if @hood_k
      o
    end

    # 진짜 네모 박스인가: 면이 6개(네모 상자)거나 8·10개(ㄱ자·ㄷ자 덩어리)이고, 안에 다른 그룹이 없어야 한다.
    # 벽·바닥·집 전체처럼 박스가 아닌 것을 클릭했을 때 그것을 가구로 바꾸지 않게 한다
    def self.boxy?(ents)
      list = ents.to_a
      return false if list.any? { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
      [6, 8, 10].include?(list.grep(Sketchup::Face).size)
    rescue StandardError
      false
    end

    # 선택 도구로 골라 둔 박스(그룹·컴포넌트 하나)를 박스로 읽는다. 앞면 = 화면을 보는 쪽에 가장 가까운 옆면. 못 읽으면 nil
    def self.box_of(view, top)
      return nil unless (top.is_a?(Sketchup::Group) || top.is_a?(Sketchup::ComponentInstance)) && top.valid? && top.get_attribute(DICT, 'kind').nil?
      return nil unless boxy?(top.definition.entities)
      eye = view.camera.direction.reverse
      nrm = Geom::Vector3d.new(eye.x, eye.y, 0)
      return nil if nrm.length.to_f < 1.0e-9
      nrm.normalize!
      t = DabinFurniture.et * top.transformation
      bb = top.definition.bounds
      pts = (0..7).map { |i| bb.corner(i).transform(t) }
      cands = [t.xaxis, t.xaxis.reverse, t.yaxis, t.yaxis.reverse].map { |v| Geom::Vector3d.new(v.x, v.y, 0) }.select { |v| v.length.to_f > 1.0e-9 }
      cands.each(&:normalize!)
      out = cands.max_by { |v| v % nrm }
      return nil unless out
      right = Z_AXIS * out
      base = pts.first
      rs = pts.map { |q| (q - base) % right }; os = pts.map { |q| (q - base) % out }; zs = pts.map { |q| q.z.to_f }
      w = (rs.max - rs.min) * 25.4; d = (os.max - os.min) * 25.4; h = (zs.max - zs.min) * 25.4
      return nil if w < 150.0 || d < 100.0 || h < 150.0
      origin = Geom::Point3d.new(base.x, base.y, zs.min).offset(right, rs.min).offset(out, os.min)
      { ents: [top], plan: { origin: origin, right: right, out: out, w: w }, h: h, d: d }
    rescue StandardError => e
      DabinFurniture.log("고른 박스 읽기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 마우스 아래의 박스를 읽는다. { ents: 지울 것들, plan:, h:, d: } 또는 nil
    # 박스의 네 옆면 가운데 벽(또는 다른 것)에 붙어 있는 면을 찾아, 그 반대쪽(앞)을 돌려준다. 벽에 붙은 면이 여럿이면 가로가 긴 쪽이 앞. 못 찾으면 nil
    def wall_front(model, top, face, tr)
      if top
        t = top.transformation; bb = top.definition.bounds
        pts = (0..7).map { |i| bb.corner(i).transform(t) }
        dirs = [t.xaxis, t.yaxis]
      else
        return nil unless face.is_a?(Sketchup::Face)
        pts = face.all_connected.grep(Sketchup::Edge).flat_map { |e| [e.start.position.transform(tr), e.end.position.transform(tr)] }
        e0 = face.edges.max_by { |e| e.length.to_f }
        d0 = e0.end.position.transform(tr) - e0.start.position.transform(tr)
        dirs = [d0, Z_AXIS * d0]
      end
      dirs = dirs.map { |v| Geom::Vector3d.new(v.x, v.y, 0) }.select { |v| v.length.to_f > 1.0e-9 }
      dirs.each(&:normalize!)
      return nil if dirs.size < 2 || pts.size < 8
      zs = pts.map { |q| q.z.to_f }
      zm = (zs.min + zs.max) / 2.0
      mm = 1.0 / 25.4
      best = nil
      dirs.flat_map { |v| [v, v.reverse] }.each do |v|
        r = Z_AXIS * v
        os = pts.map { |q| q.x.to_f * v.x + q.y.to_f * v.y }
        rs = pts.map { |q| q.x.to_f * r.x + q.y.to_f * r.y }
        rc = (rs.min + rs.max) / 2.0
        ob = os.min - 2.0 * mm                                           # 뒤쪽 면에서 2 밖
        back = Geom::Point3d.new(r.x * rc + v.x * ob, r.y * rc + v.y * ob, zm)
        hit = model.raytest([back, v.reverse], true)
        next unless hit && back.distance(hit[0]).to_f < 40.0 * mm         # 뒤에 벽이 붙어 있다
        width = rs.max - rs.min
        best = [width, v] if best.nil? || width > best[0]
      end
      best && best[1]
    rescue StandardError => e
      DabinFurniture.log("벽 쪽 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    # ㄱ자·ㄷ자 덩어리의 윗면(topf)에서, 점 pw 에 가장 가까운 다리의 앞면을 찾는다. 앞면 = 안으로 꺾인 모서리에 닿아 있는 세로 면(방 쪽 면).
    #   돌려주는 것: [그 면, 바깥(방 쪽) 방향] · 네모 박스이거나 못 찾으면 nil
    # ㄱ자·ㄷ자 덩어리 윗면에서 모든 다리의 앞면(방 쪽 면)을 찾는다: [[면, 앞 방향]…] (안쪽 모서리에 닿은 변마다 하나)
    def leg_fronts(t, topf)
      vs = topf.outer_loop.vertices
      n = vs.size
      return [] if n < 6
      ps = vs.map { |v| v.position.transform(t) }
      area = 0.0
      n.times { |i| a = ps[i]; b = ps[(i + 1) % n]; area += a.x.to_f * b.y.to_f - b.x.to_f * a.y.to_f }
      sg = area >= 0 ? 1.0 : -1.0
      reflex = (0...n).select do |i|
        a = ps[i - 1]; b = ps[i]; c = ps[(i + 1) % n]
        ((b.x.to_f - a.x.to_f) * (c.y.to_f - b.y.to_f) - (b.y.to_f - a.y.to_f) * (c.x.to_f - b.x.to_f)) * sg < -1.0e-6
      end
      res = []
      topf.outer_loop.edges.each do |e|
        ia = vs.index(e.start); ib = vs.index(e.end)
        next unless ia && ib && (reflex.include?(ia) || reflex.include?(ib))
        ff = (e.faces - [topf]).find { |f| f.valid? && f.normal.transform(t).normalize.z.abs < 0.1 }
        next unless ff
        a = ps[ia]; b = ps[ib]
        out = ff.normal.transform(t)
        out = Geom::Vector3d.new(out.x, out.y, 0)
        next if out.length.to_f < 1.0e-9
        out.normalize!
        mid = Geom::Point3d.new((a.x.to_f + b.x.to_f) / 2.0, (a.y.to_f + b.y.to_f) / 2.0, a.z.to_f).offset(out, 5.0 / 25.4)
        out.reverse! if topf.classify_point(mid.transform(t.inverse).project_to_plane(topf.plane)) == Sketchup::Face::PointInside
        res << [ff, out]
      end
      res
    rescue StandardError => e
      DabinFurniture.log("다리 앞면들 찾기 오류: #{e.class}: #{e.message}")
      []
    end

    def leg_front(t, topf, pw)
      vs = topf.outer_loop.vertices
      n = vs.size
      return nil if n < 6
      ps = vs.map { |v| v.position.transform(t) }
      area = 0.0
      n.times { |i| a = ps[i]; b = ps[(i + 1) % n]; area += a.x.to_f * b.y.to_f - b.x.to_f * a.y.to_f }
      sg = area >= 0 ? 1.0 : -1.0
      reflex = (0...n).select do |i|
        a = ps[i - 1]; b = ps[i]; c = ps[(i + 1) % n]
        ((b.x.to_f - a.x.to_f) * (c.y.to_f - b.y.to_f) - (b.y.to_f - a.y.to_f) * (c.x.to_f - b.x.to_f)) * sg < -1.0e-6
      end
      return nil if reflex.empty?
      best = nil
      topf.outer_loop.edges.each do |e|
        ia = vs.index(e.start); ib = vs.index(e.end)
        next unless ia && ib && (reflex.include?(ia) || reflex.include?(ib))
        ff = (e.faces - [topf]).find { |f| f.valid? && f.normal.transform(t).normalize.z.abs < 0.1 }
        next unless ff
        a = ps[ia]; b = ps[ib]
        dx = b.x.to_f - a.x.to_f; dy = b.y.to_f - a.y.to_f
        len2 = dx * dx + dy * dy
        next if len2 < 1.0e-9
        u = [[((pw.x.to_f - a.x.to_f) * dx + (pw.y.to_f - a.y.to_f) * dy) / len2, 0.0].max, 1.0].min
        dist = Math.hypot(pw.x.to_f - (a.x.to_f + dx * u), pw.y.to_f - (a.y.to_f + dy * u))
        best = [dist, ff, a, b] if best.nil? || dist < best[0]
      end
      return nil unless best
      _, ff, a, b = best
      out = ff.normal.transform(t)
      out = Geom::Vector3d.new(out.x, out.y, 0)
      return nil if out.length.to_f < 1.0e-9
      out.normalize!
      mid = Geom::Point3d.new((a.x.to_f + b.x.to_f) / 2.0, (a.y.to_f + b.y.to_f) / 2.0, a.z.to_f).offset(out, 5.0 / 25.4)
      loc = mid.transform(t.inverse)
      out.reverse! if topf.classify_point(loc.project_to_plane(topf.plane)) == Sketchup::Face::PointInside      # 면의 겉이 뒤집혀 있어도 방 쪽(덩어리 밖)을 앞으로
      [ff, out]
    rescue StandardError => e
      DabinFurniture.log("다리 앞면 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    def read_box(view, x, y)
      model = view.model
      ph = view.pick_helper
      ph.do_pick(x, y)
      path = ph.path_at(0)
      return nil unless path && !path.empty?
      face = path.last
      tr = ph.transformation_at(0)
      top = path.find { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
      if top && %w[upper upperset].include?(top.get_attribute(DICT, 'kind').to_s)
        # 이미 만든 상부장을 고칠 때도 윗면으로만 인식한다 (앞면 · 문짝 쪽으로는 잡지 않는다 — 새 박스와 같은 방식)
        return nil unless face.is_a?(Sketchup::Face) && face.normal.transform(tr).normalize.z > 0.7
      end
      if top && %w[lower island top ptop].include?(top.get_attribute(DICT, 'kind').to_s)
        # 이미 만든 하부장 · 아일랜드도 윗면(위를 보는 면)으로만 인식한다. 상판 옆 · 상판 내림 · 문짝 쪽 면을 가리키면 잡지 않는다 (새 박스 · 상부장과 같은 방식)
        nv = face.is_a?(Sketchup::Face) ? face.normal.transform(tr) : nil
        return nil unless nv && nv.length.to_f > 1.0e-9 && nv.z.to_f / nv.length.to_f > 0.7
      end
      if top && top.get_attribute(DICT, 'kind')
        # 이미 만든 가구: 클릭해서 고칠 수 있다 (붙박이장·화장대·키큰장·상부장 = 만들 때 적어 둔 설정을 불러온다, 하부장 = 아래)
        if top.get_attribute(DICT, 'kind') == 'ptop'          # 도안으로 만든 가구의 상판: 만들 때의 도안을 그대로 다시 연다
          return path.first.equal?(top) && defined?(Plan) && Plan.respond_to?(:read_made) && top.get_attribute(DICT, 'pbox') ? Plan.read_made(model, top) : nil
        end
        if path.first.equal?(top) && top.get_attribute(DICT, 'tab') && DabinFurniture.respond_to?(:read_snap)
          sb = DabinFurniture.read_snap(top)
          return sb if sb
        end
        if path.first.equal?(top) && defined?(Closet) && Closet.respond_to?(:set_tab) && Closet.set_tab(top)      # 가구 세트(ㄱ자·ㄴ자·ㄷ자 한 덩어리): 마우스가 올라간 쪽 다리를 고친다
          ip = view.inputpoint(x, y)
          return ip && ip.valid? ? Closet.read_set_leg(top, ip.position) : nil
        end
        return nil unless path.first.equal?(top) && defined?(Lower) && Lower.respond_to?(:read_made)
        # 이미 만든 하부장은 위(상판)를 가리켰을 때만 고친다. 옆(문 쪽 · 옆판)을 가리키면 잡지 않는다.
        kd = top.get_attribute(DICT, 'kind').to_s
        if kd == 'set'      # 코너로 이어진 세트(한 덩어리): 옆에서는 아직 안 만든 다리(박스)만 잡는다
          ip = view.inputpoint(x, y)
          lb = ip && ip.valid? ? Lower.read_leg(model, top, ip.position) : nil
          return lb && lb[:pendleg] ? trim_made(model, lb) : nil      # 아직 안 만든 다리: 먼저 만든 다리가 앞을 가린 쪽은 그 앞에서부터만 표시
        end
        if kd == 'top'      # 세트에 딸린 상판: 그 세트에서 마우스가 올라간 쪽 다리를 고친다
          sid = top.get_attribute(DICT, 'of')
          set = sid ? model.active_entities.grep(Sketchup::Group).find { |q| q.valid? && q.get_attribute(DICT, 'kind') == 'set' && q.get_attribute(DICT, 'sid') == sid } : nil
          return nil unless set
          ip = view.inputpoint(x, y)
          lb = ip && ip.valid? ? Lower.read_leg(model, set, ip.position) : nil
          return lb && lb[:pendleg] ? nil : lb
        end
        return nil if %w[lower island].include?(kd) && path.none? { |e| e.is_a?(Sketchup::Group) && e.name.to_s == '상판' }
        return Lower.read_made(model, top)
      end
      eye_dir = view.camera.direction.reverse
      nrm = nil
      if face.is_a?(Sketchup::Face)
        nrm = face.normal.transform(tr)
        nrm = nil if nrm.length.to_f < 1.0e-9 || nrm.z.to_f.abs / nrm.length.to_f > 0.5
      end
      topface = nrm.nil? && face.is_a?(Sketchup::Face)      # 윗면(누운 면)을 가리켰다
      if nrm.nil? && %w[plan lower island].include?(Hub.mode)          # 윗면을 가리켰다: 화면의 아래쪽이 도안의 아래쪽(앞)이 되게 한다 (위에서 똑바로 내려다볼 때도 읽힌다)
        cu = view.camera.up
        dn = Geom::Vector3d.new(-cu.x, -cu.y, 0)
        nrm = dn if dn.length.to_f > 1.0e-6
      end
      if topface && Hub.mode == 'upper'      # 상부장 탭에서 박스의 윗면을 가리켰다: 벽에 붙은 쪽을 뒤로 본다 (앞 = 벽 반대쪽) — 인식과 벽면 고르기를 한 번에
        wf = wall_front(model, top, face, tr)
        nrm = wf if wf
      end
      nrm ||= eye_dir
      nrm = Geom::Vector3d.new(nrm.x, nrm.y, 0)
      return nil if nrm.length.to_f < 1.0e-9
      nrm.normalize!
      if top
        return nil unless BoxTool.boxy?(top.definition.entities)      # 벽·집 전체 같은 것은 박스가 아니다
        t = top.transformation
        bb = top.definition.bounds
        pts = (0..7).map { |i| bb.corner(i).transform(t) }
        cands = [t.xaxis, t.xaxis.reverse, t.yaxis, t.yaxis.reverse].map { |v| Geom::Vector3d.new(v.x, v.y, 0) }.select { |v| v.length.to_f > 1.0e-9 }
        cands.each(&:normalize!)
        out = cands.max_by { |v| v % nrm }
        if topface && Hub.mode == 'upper' && wf.nil? && out      # 상부장 박스가 벽에서 떨어져 있어 벽으로 앞을 못 정했다: 문은 늘 긴 쪽에 달린다 → 짧은 끝이 앞으로 잡히지 않게 긴 변 쪽(화면을 향한 쪽)을 앞으로 한다
          c0 = bb.corner(0).transform(t); vx = bb.corner(1).transform(t) - c0; vy = bb.corner(2).transform(t) - c0
          if vx.length.to_f > 1.0e-6 && vy.length.to_f > 1.0e-6
            along_x = (out % Geom::Vector3d.new(vx.x, vx.y, 0).normalize).abs > 0.7
            depth = along_x ? vx.length.to_f : vy.length.to_f; width = along_x ? vy.length.to_f : vx.length.to_f
            if depth > width + 1.0 / 25.4
              side = cands.select { |v| (v % out).abs < 0.3 }
              out = side.max_by { |v| v % nrm } unless side.empty?
            end
          end
        end
        ents = [top]
      else
        return nil unless face.is_a?(Sketchup::Face)
        all = face.all_connected
        return nil unless BoxTool.boxy?(all)                          # 그냥 그린 것도 네모 상자(또는 ㄱ·ㄷ자) 하나일 때만
        pts = all.grep(Sketchup::Edge).flat_map { |e| [e.start.position, e.end.position] }
        return nil if pts.size < 8
        out = nrm
        if topface                                                    # 그룹이 아닌 그냥 그린 박스의 윗면: 앞 방향을 화면 방향 그대로 쓰면 박스와 비스듬해진다 → 윗면의 변에 직각인 방향으로 맞춘다
          cs = face.outer_loop.edges.map do |e|
            v = e.end.position.transform(tr) - e.start.position.transform(tr)
            v = Geom::Vector3d.new(v.x, v.y, 0)
            next nil if v.length.to_f < 1.0e-6
            len = v.length.to_f
            v.normalize!
            [[Geom::Vector3d.new(-v.y, v.x, 0), len], [Geom::Vector3d.new(v.y, -v.x, 0), len]]
          end.compact.flatten(1)
          unless cs.empty?
            if Hub.mode == 'upper' && wf.nil?                         # 상부장: 벽으로 앞을 못 정했으면 긴 변 쪽이 앞 (문은 긴 쪽에 달린다)
              mx = cs.map { |_v, l| l }.max
              cs = cs.select { |_v, l| l > mx - 1.0 / 25.4 }
            end
            out = cs.max_by { |v, _l| v % nrm }[0]
            nrm = out
          end
        end
        ents = all
      end
      return nil unless out
      # ㄱ자·ㄷ자로 한 덩어리로 그린 박스: 클릭한 면이 있는 다리 하나를 박스로 읽는다 (클릭하면 다리별 박스로 나눈다)
      fs = top ? top.definition.entities.grep(Sketchup::Face) : all.grep(Sketchup::Face)
      if Hub.mode == 'plan'            # 도안 탭: 네모·ㄱ자·ㄷ자·단이 진 모양을 나누지 않고 바닥 모양 그대로 읽는다
        return plan_box(fs, top ? top.transformation : Geom::Transformation.new, face, tr, ents, nrm)
      end
      if topface && %w[lower island].include?(Hub.mode)      # 하부장·아일랜드 탭에서 박스의 윗면을 가리켰다: 윗면 모양으로 읽어 도안으로 연다 (네모도)
        pb = plan_box(fs, top ? top.transformation : Geom::Transformation.new, face, tr, ents, nrm)
        if pb.is_a?(Hash)                                           # 화면에는 상부장과 똑같이, 가리킨 윗면을 파랗게 칠해 표시한다
          begin
            mesh = face.mesh
            pb[:hovtop] = { loop: face.outer_loop.vertices.map { |v| v.position.transform(tr) },
                            tris: (1..mesh.count_polygons).flat_map { |i| mesh.polygon_points_at(i).map { |q| q.transform(tr) } } }
          rescue StandardError
            nil
          end
        end
        return pb if pb
      end
      return nil if !topface && %w[lower island upper].include?(Hub.mode)      # 하부장·아일랜드는 박스 윗면으로만 인식한다 (앞면·문짝 쪽 면을 가리켜도 읽지 않는다 — 두 가지 방식이 섞여 헷갈리지 않게)
      if Hub.mode == 'island'          # 아일랜드: 한쪽은 곧고 반대쪽이 한 번 꺾인(깊이가 두 가지인) 덩어리는 나누지 않고 통째로 아일랜드 하나로 읽는다
        sb = step_box(fs, top ? top.transformation : Geom::Transformation.new, face, tr, ents)
        return sb if sb
      end
      tsel = nil
      if topface && Hub.mode == 'upper'      # 상부장: ㄱ자·ㄷ자 덩어리의 윗면을 가리켰다 → 마우스가 올라간 다리의 앞면(방 쪽 면)을 누른 것으로 읽는다
        begin                                 # 화면에는 가리킨 윗면 전체를 파랗게 표시한다 (윗면으로 인식했다는 표시)
          mesh = face.mesh
          tsel = { loop: face.outer_loop.vertices.map { |v| v.position.transform(tr) },
                   tris: (1..mesh.count_polygons).flat_map { |i| mesh.polygon_points_at(i).map { |q| q.transform(tr) } } }
        rescue StandardError
          tsel = nil
        end
        ip = view.inputpoint(x, y)
        lf = ip && ip.valid? ? leg_front(top ? top.transformation : Geom::Transformation.new, face, ip.position) : nil
        if lf
          face = lf[0]; out = lf[1]
        end
      end
      bent = bent_box(fs, top ? top.transformation : Geom::Transformation.new, face, tr, out, ents)
      if bent.is_a?(Hash)                                           # ㄱ·ㄷ자 덩어리의 다리도, 먼저 만든 가구가 앞을 가린 쪽은 그 앞까지만
        rb = trim_made(model, bent)
        rb[:topsel] = tsel if rb.is_a?(Hash) && tsel
        if rb.is_a?(Hash) && tsel && Hub.mode == 'upper' && rb[:split] && rb[:split][:poly].size == 6      # 상부장 ㄱ자 박스: 옆 다리도 같이 읽어 둔다 → 설정창에서 장을 골라 가며 정하고, 한 번에 둘 다 만든다
          t0 = top ? top.transformation : Geom::Transformation.new
          ms = leg_fronts(t0, path.last.is_a?(Sketchup::Face) ? path.last : face).reject { |ff, _o| ff == face }.map { |ff, o2| bent_box(fs, t0, ff, tr, o2, ents) }.select { |q| q.is_a?(Hash) }
          rb[:mates] = ms if ms.size == 1
        end
        if rb.is_a?(Hash) && tsel && Hub.mode == 'upper' && rb[:leg3] && rb[:split] && rb[:split][:poly].size == 8      # 상부장 ㄷ자: 나머지 두 다리도 같이 읽어 둔다
          t0 = top ? top.transformation : Geom::Transformation.new
          ms = leg_fronts(t0, path.last.is_a?(Sketchup::Face) ? path.last : face).reject { |ff, _o| ff == face }.map { |ff, o2| bent_box(fs, t0, ff, tr, o2, ents) }.select { |q| q.is_a?(Hash) && q[:leg3] && q[:leg3] != rb[:leg3] }
          rb[:mates3] = ms if ms.size == 2 && ms[0][:leg3] != ms[1][:leg3]
        end
        return rb
      end
      return nil if bent == :no
      right = Z_AXIS * out
      base = pts.first
      rs = pts.map { |q| (q - base) % right }; os = pts.map { |q| (q - base) % out }; zs = pts.map { |q| q.z.to_f }
      w = (rs.max - rs.min) * 25.4; d = (os.max - os.min) * 25.4; h = (zs.max - zs.min) * 25.4
      return nil if w < 150.0 || d < 100.0 || h < 150.0
      origin = Geom::Point3d.new(base.x, base.y, zs.min).offset(right, rs.min).offset(out, os.min)
      rb = trim_made(model, { ents: ents, plan: { origin: origin, right: right, out: out, w: w }, h: h, d: d })
      rb[:topsel] = tsel if rb.is_a?(Hash) && tsel
      rb
    rescue StandardError => e
      DabinFurniture.log("박스 읽기 오류: #{e.class}: #{e.message}")
      nil
    end

    # ㄱ자의 다음 다리: 박스 끝의 앞을 먼저 만든 가구가 가리고 있으면, 그 가구의 문 면(휠라 자리)까지만 박스로 본다.
    #   가려진 구석까지 통을 넣지 않고, 먼저 만든 가구 앞에서 시작해 코너(휠라)로 만난다. 하부장은 자기 방식대로 하므로 건드리지 않는다
    def trim_made(model, box)
      return box if Hub.mode == 'island'                          # 아일랜드는 혼자 서 있는 가구라 옆 가구에 맞춰 줄이지 않는다
      return box if Hub.mode == 'upper'                           # 상부장: 코너에서 나중에 만드는 장은 줄이지 않고 벽까지 간다 (가려지는 앞은 코너 EP 한 장) — 줄이면 구석이 비어 버린다
      low = Hub.mode == 'lower'                                   # 하부장: 통은 자기 방식(멍장·세트)대로 두고, 인식 표시만 먼저 만든 가구 앞에서 시작하게 한다
      pl = box[:plan]; w = pl[:w]; dd = box[:d]; h = box[:h]; mm = 1.0 / 25.4
      at = lambda { |p| v = p - pl[:origin]; [(v % pl[:right]) / mm, (v % pl[:out]) / mm, v.z.to_f / mm] }
      et = DabinFurniture.et
      cut = { l: 0.0, r: 0.0 }
      recs = []                                                    # [변환, 크기] — 맨 위의 만든 가구들 + 하부장 세트 안의 만든 다리들
      model.active_entities.grep(Sketchup::Group).each do |g|
        next if !g.valid? || g.get_attribute(DICT, 'kind').nil?
        if g.get_attribute(DICT, 'kind') == 'set' && defined?(Lower) && Lower.respond_to?(:legs_of)
          Lower.legs_of(g).each { |lg| recs << [et * g.transformation * Geom::Transformation.new(lg['t']), lg['dim'], nil] unless lg['pend'] }
          next
        end
        if defined?(Closet) && Closet.respond_to?(:set_tab) && Closet.set_tab(g)
          Closet.shoe_legs_of(g).each { |lg| recs << [et * g.transformation * Geom::Transformation.new(lg['t']), lg['dim'], nil] unless box[:sset] && box[:uid] == lg['uid'] }
          next
        end
        next if box[:ents].include?(g)
        dim = g.get_attribute(DICT, 'dim')
        dim = [g.get_attribute(DICT, 'w'), g.get_attribute(DICT, 'h'), g.get_attribute(DICT, 'd')] unless dim.is_a?(Array) && dim.size == 3
        recs << [et * g.transformation, dim, g]
      end
      recs.each do |tw, dim, g|
        next if (tw.xaxis.normalize % pl[:right]).abs > 0.2 || tw.zaxis.normalize.z < 0.9
        pts = if dim.is_a?(Array) && dim.size == 3 && dim.all? { |v| v.is_a?(Numeric) }
                [0.0, dim[0].to_f].flat_map { |x| [0.0, -dim[2].to_f].flat_map { |y| [0.0, dim[1].to_f].map { |z| Geom::Point3d.new(x * mm, y * mm, z * mm).transform(tw) } } }
              elsif g
                bb = g.definition.bounds; (0..7).map { |i| bb.corner(i).transform(tw) }
              end
        next unless pts
        q = pts.map { |p| at.call(p) }
        xs = q.map { |v| v[0] }.minmax; ds = q.map { |v| v[1] }.minmax; zs = q.map { |v| v[2] }.minmax
        next if [zs[1], h].min - [zs[0], 0.0].max < 100.0
        next unless ds[0] >= dd - 60.0 && ds[0] <= dd + 100.0      # 내 앞면 바로 앞에 서 있는 가구만
        [[:l, xs[0], xs[1]], [:r, w - xs[1], w - xs[0]]].each do |side, a, b|
          cut[side] = [cut[side], b].max if a <= 120.0 && b >= 150.0 && b <= 900.0 && b < w - 250.0
        end
      end
      return box if cut[:l] <= 0.0 && cut[:r] <= 0.0
      return box.merge(show: [cut[:l], w - cut[:r]]) if low
      npl = pl.merge(origin: pl[:origin].offset(pl[:right], cut[:l] * mm), w: w - cut[:l] - cut[:r])
      pre = (box[:pre] || {}).dup
      pre[:l] = { t: :butt, x: 0.0 } if cut[:l].positive?
      pre[:r] = { t: :butt, x: 0.0 } if cut[:r].positive?
      box.merge(plan: npl, pre: pre, trim: cut)
    rescue StandardError => e
      DabinFurniture.log("먼저 만든 가구까지 줄이기 오류: #{e.class}: #{e.message}")
      box
    end

    # 도안 탭용: 바닥 모양(직각으로만 꺾인 한 덩어리)을 그대로 읽는다. 마우스를 올린 면이 보는 쪽이 도안의 아래쪽(앞)이 된다.
    #   돌려주는 것: 박스(가로·깊이 = 전체 크기) + poly2 = 위에서 본 모양 [[x, y]…] (mm · x 오른쪽 · y 는 뒤에서 앞으로) · 아니면 nil
    def plan_box(faces, t, face, tr, ents, eye_dir)
      mm = 1.0 / 25.4
      hz = faces.select { |f| f.valid? && f.normal.transform(t).normalize.z.abs > 0.99 }
      return nil if hz.size < 2
      zof = lambda { |f| f.vertices.first.position.transform(t).z.to_f }
      bot = hz.min_by { |f| zof.call(f) }
      z0 = zof.call(bot); z1 = zof.call(hz.max_by { |f| zof.call(f) })
      poly = bot.outer_loop.vertices.map { |v| q = v.position.transform(t); Geom::Point3d.new(q.x, q.y, 0) }
      n = poly.size
      return nil unless n >= 4 && n <= 16 && n.even? && bot.loops.size == 1 && z1 - z0 >= 150.0 * mm
      u = (poly[1] - poly[0]); return nil if u.length.to_f < 1.0e-6
      u.normalize!; v = Z_AXIS * u
      return nil unless (0...n).all? { |i| d = poly[(i + 1) % n] - poly[i]; d.length.to_f > 1.0e-6 && ((d.normalize % u).abs < 0.02 || (d.normalize % v).abs < 0.02) }
      fn = nil
      if face.is_a?(Sketchup::Face)
        q = face.normal.transform(tr)
        fn = Geom::Vector3d.new(q.x, q.y, 0) if q.length.to_f > 1.0e-9 && q.z.to_f.abs / q.length.to_f < 0.5
      end
      fn ||= Geom::Vector3d.new(eye_dir.x, eye_dir.y, 0) if eye_dir
      return nil unless fn && fn.length.to_f > 1.0e-9
      fn.normalize!
      # 도안은 언제나 긴 쪽이 가로로 눕게 그린다 (보는 방향에 따라 세로로 서지 않게). 위아래는 보는 쪽에 가까운 쪽이 아래
      eu = poly.map { |q| (q - poly[0]) % u }; ev = poly.map { |q| (q - poly[0]) % v }
      lu = eu.max - eu.min; lv = ev.max - ev.min
      cand = (lu - lv).abs < 1.0 * mm ? [u, u.reverse, v, v.reverse] : (lu > lv ? [v, v.reverse] : [u, u.reverse])
      out = cand.max_by { |q| q % fn }
      right = Z_AXIS * out
      base = poly[0]
      rs = poly.map { |q| (q - base) % right }; ss = poly.map { |q| (q - base) % out }
      r0 = rs.min; s0 = ss.min
      w = (rs.max - r0) / mm; d = (ss.max - s0) / mm
      return nil if w < 150.0 || d < 100.0
      origin = Geom::Point3d.new(base.x, base.y, z0).offset(right, r0).offset(out, s0)
      { ents: ents, plan: { origin: origin, right: right, out: out, w: w }, h: (z1 - z0) / mm, d: d, label: '도안 (이 면이 아래쪽)',
        poly2: (0...n).map { |i| [((rs[i] - r0) / mm).round(1), ((ss[i] - s0) / mm).round(1)] } }
    rescue StandardError => e2
      DabinFurniture.log("도안 박스 읽기 오류: #{e2.class}: #{e2.message}")
      nil
    end

    # 아일랜드용: 바닥 모양이 꼭짓점 6개(한 번 꺾인 모양)인 덩어리를 나누지 않고 통째로 읽는다. 앞(문) = 마우스를 올린 면이 보는 쪽.
    #   그쪽이 곧게 뻗은 쪽이면: 앞 장이 끝에서 끝까지, 더 나온 부분이 뒤쪽            → step = { x0, x1 = 더 나온 부분의 가로 범위, d1 = 얕은 쪽 깊이, front: false }
    #   그쪽이 꺾인 쪽이면   : 앞 장은 더 나온 부분의 폭만, 곧은 쪽 전체가 뒤쪽         → step = { x0, x1 = 앞 장(더 나온 부분)의 가로 범위, d1 = 곧은 쪽 띠의 깊이, front: true }
    #   돌려주는 것: 박스(가로 = 전체 가로, 깊이 = 전체 깊이) + step · 아니면 nil. (면이 아니라 윗면 등을 가리키면 곧게 뻗은 긴 쪽을 앞으로 본다)
    def step_box(faces, t, face, tr, ents)
      mm = 1.0 / 25.4
      hz = faces.select { |f| f.valid? && f.normal.transform(t).normalize.z.abs > 0.99 }
      return nil if hz.size < 2
      zof = lambda { |f| f.vertices.first.position.transform(t).z.to_f }
      bot = hz.min_by { |f| zof.call(f) }
      z0 = zof.call(bot); z1 = zof.call(hz.max_by { |f| zof.call(f) })
      poly = bot.outer_loop.vertices.map { |v| q = v.position.transform(t); Geom::Point3d.new(q.x, q.y, 0) }
      n = poly.size
      return nil unless n == 6 && bot.loops.size == 1 && z1 - z0 >= 150.0 * mm
      segs = (0...n).map { |i| [poly[i], poly[(i + 1) % n]] }
      u = (poly[1] - poly[0]); return nil if u.length.to_f < 1.0e-6
      u.normalize!; v = Z_AXIS * u
      return nil unless segs.all? { |a, b| d = b - a; d.length.to_f > 1.0e-6 && ((d.normalize % u).abs < 0.02 || (d.normalize % v).abs < 0.02) }
      out = nil
      if face.is_a?(Sketchup::Face)
        fn = face.normal.transform(tr)
        if fn.length.to_f > 1.0e-9 && fn.z.to_f.abs / fn.length.to_f < 0.5
          fn = Geom::Vector3d.new(fn.x, fn.y, 0).normalize
          out = [u, u.reverse, v, v.reverse].max_by { |q| q % fn }
        end
      end
      unless out          # 가리킨 면으로 못 정하면: 끝에서 끝까지 곧게 뻗은 변 가운데 긴 쪽의 바깥
        cen = Geom::Point3d.new(poly.sum { |q| q.x.to_f } / n, poly.sum { |q| q.y.to_f } / n, 0)
        full = segs.select { |a, b| dir = (b - a).normalize; pr = poly.map { |q| (q - poly[0]) % dir }; ((b - a).length.to_f - (pr.max - pr.min)).abs < 1.0 * mm }
        return nil if full.empty?
        a, b = full.max_by { |p0, p1| (p1 - p0).length.to_f }
        out = Z_AXIS * (b - a).normalize
        out = out.reverse if (cen - a) % out > 0
      end
      right = Z_AXIS * out
      base = poly[0]
      rs = poly.map { |q| (q - base) % right }; ss = poly.map { |q| (q - base) % out }
      r0 = rs.min; r1 = rs.max; s0 = ss.min; s1 = ss.max
      lv = ss.sort.each_with_object([]) { |sv, acc| acc << sv if acc.empty? || (sv - acc.last).abs > 1.0 * mm }
      return nil unless lv.size == 3
      sm = lv[1]
      at = lambda { |sv| idx = (0...n).select { |i| (ss[i] - sv).abs < 1.0 * mm }; idx.map { |i| rs[i] }.minmax }
      fa, fb = at.call(s1)                          # 맨 앞 변의 가로 범위
      ba, bb = at.call(s0)                          # 맨 뒤 변의 가로 범위
      w = (r1 - r0) / mm; d2 = (s1 - s0) / mm
      if (fb - fa - (r1 - r0)).abs < 1.0 * mm        # 앞이 곧다 → 뒤가 꺾였다
        st = { x0: ((ba - r0) / mm).round(2), x1: ((bb - r0) / mm).round(2), d1: ((s1 - sm) / mm).round(2), front: false }
      elsif (bb - ba - (r1 - r0)).abs < 1.0 * mm     # 뒤가 곧다 → 앞이 꺾였다
        st = { x0: ((fa - r0) / mm).round(2), x1: ((fb - r0) / mm).round(2), d1: ((sm - s0) / mm).round(2), front: true }
      else
        return nil
      end
      return nil if w < 300.0 || d2 < 200.0 || st[:x1] - st[:x0] < 150.0 || w - (st[:x1] - st[:x0]) < 50.0 || st[:d1] < 50.0 || d2 - st[:d1] < 50.0
      return nil unless st[:x0] < 1.0 || st[:x1] > w - 1.0
      origin = Geom::Point3d.new(base.x, base.y, z0).offset(right, r0).offset(out, s0)
      { ents: ents, plan: { origin: origin, right: right, out: out, w: w }, h: (z1 - z0) / mm, d: d2, step: st, show: (st[:front] ? [st[:x0], st[:x1]] : nil) }
    rescue StandardError => e2
      DabinFurniture.log("단이 진 아일랜드 박스 읽기 오류: #{e2.class}: #{e2.message}")
      nil
    end

    # 바닥 모양이 ㄱ자(꼭짓점 6)·ㄷ자(8)인 덩어리에서, 클릭한 면이 앞면인 다리를 읽는다.
    #   그 다리는 클릭한 앞면의 길이만 차지한다 (코너 자리는 옆 다리가 벽 끝까지 가진다).
    #   돌려주는 것: 박스(Hash, :split 에 나눌 정보) · :no = ㄱ/ㄷ자인데 이 면으로는 못 읽음 · nil = ㄱ/ㄷ자가 아님
    # 상부장 ㄱ자 박스: 지금 가리킨 다리가 구석(벽)까지 가는가 — 설정창 ①에서 고른 대로 (long = 긴 장이 벽까지 · short = 짧은 장이 벽까지)
    def self.wall_me?(lens)
      md = Sketchup.read_default(DICT, 'up_wall', 'long').to_s
      return (md == 'short') ^ (lens[2].to_i == 1) if (lens[0] - lens[1]).abs <= 1.0      # 두 장의 길이가 같으면 한쪽만 벽까지 가게 방향으로 가린다
      md == 'short' ? lens[0] < lens[1] : lens[0] > lens[1]
    end

    # 상부장 ㄷ자: 설정창 ①에서 고른 조합(up_wall3)에서 이 다리의 양 끝이 구석까지 가는가 → '왼쪽 끝 · 오른쪽 끝' (1 = 구석까지)
    #   조합: 두 글자 = 왼쪽 코너 · 오른쪽 코너의 주인 (s = 옆 장 · m = 가운데 장). mm = 가운데 장이 양쪽 구석까지 · ss = 양옆 장이 구석까지 · sm · ms = 한쪽씩
    def self.key3(kind)
      ch = Sketchup.read_default(DICT, 'up_wall3', 'mm').to_s
      ch = 'mm' unless %w[mm ss sm ms].include?(ch)
      case kind
      when 'mid' then "#{ch[0] == 'm' ? 1 : 0}#{ch[1] == 'm' ? 1 : 0}"
      when 'sl' then "0#{ch[0] == 's' ? 1 : 0}"
      else "#{ch[1] == 's' ? 1 : 0}0"
      end
    end

    # ㄷ자의 한 다리를, 지금 고른 조합에 맞는 길이로
    def self.pick3(b)
      return b unless b[:alts3]
      (b[:alts3][key3(b[:leg3])] || b).merge(alts3: b[:alts3], leg3: b[:leg3])
    end

    # ㄱ자 박스의 윗면 표시 (상부장): 구석(벽)까지 가는 장 = 진한 파랑 · 그 앞에서 시작하는 장 = 연한 색 · 둘 사이 보라 선 = 코너 EP · 코너 활용이면 전체 초록
    def self.draw_corner_top(view, box, legs = nil)
      ts = box[:topsel]; sp = box[:split]
      return false unless ts && sp && sp[:rect]
      up = Geom::Vector3d.new(0, 0, sp[:h].to_f + 2.0 / 25.4)
      cno = Sketchup.read_default(DICT, 'up_cno', '0').to_s == '1'
      dark = Sketchup::Color.new(31, 100, 214, 235); light = Sketchup::Color.new(176, 205, 245, 235)
      if box[:leg3]                                                # ㄷ자: 구석을 가진 장마다 진한 파랑 (세 장을 한꺼번에 칠한다)
        legs ||= [box] + (box[:mates3] || []).map { |m| BoxTool.pick3(m) }
        z0 = sp[:rect][0].z
        view.drawing_color = cno ? Sketchup::Color.new(120, 205, 170, 235) : light
        view.draw(GL_TRIANGLES, ts[:tris].map { |q| Geom::Point3d.new(q.x, q.y, z0) + up })
        poly0 = sp[:poly].map { |q| Geom::Point3d.new(q.x, q.y, 0) }
        unless cno
          legs.each do |lg|
            next unless lg[:split] && lg[:alts3] && BoxTool.key3(lg[:leg3]).include?('1')
            rc = lg[:split][:rect].map { |q| q + up + Geom::Vector3d.new(0, 0, 1.0 / 25.4) }
            view.drawing_color = dark
            view.draw(GL_QUADS, rc)
            cx = rc.map(&:x).sum / 4.0; cy = rc.map(&:y).sum / 4.0
            4.times do |i|
              a = rc[i]; b = rc[(i + 1) % 4]
              mx = (a.x + b.x) / 2.0; my = (a.y + b.y) / 2.0
              v = Geom::Vector3d.new(mx - cx, my - cy, 0)
              next if v.length.to_f < 1.0e-6
              v.length = 10.0 / 25.4
              next unless Geom.point_in_polygon_2D(Geom::Point3d.new(mx + v.x, my + v.y, 0), poly0, false)
              view.line_stipple = ''; view.line_width = 7; view.drawing_color = Sketchup::Color.new(127, 119, 221)
              view.draw(GL_LINES, [a, b])
            end
          end
        end
        view.line_stipple = ''; view.line_width = 3
        view.drawing_color = Sketchup::Color.new(15, 63, 150)
        view.draw(GL_LINE_LOOP, ts[:loop].map { |q| Geom::Point3d.new(q.x, q.y, z0) + up })
        return true
      end
      view.drawing_color = cno ? Sketchup::Color.new(120, 205, 170, 235) : (box[:wall] ? light : dark)
      view.draw(GL_TRIANGLES, ts[:tris].map { |q| Geom::Point3d.new(q.x, q.y, sp[:rect][0].z) + up })
      rc = sp[:rect].map { |q| q + up + Geom::Vector3d.new(0, 0, 1.0 / 25.4) }
      unless cno
        view.drawing_color = box[:wall] ? dark : light
        view.draw(GL_QUADS, rc)
      end
      view.line_stipple = ''; view.line_width = 3
      view.drawing_color = Sketchup::Color.new(15, 63, 150)
      view.draw(GL_LINE_LOOP, ts[:loop].map { |q| Geom::Point3d.new(q.x, q.y, sp[:rect][0].z) + up })
      unless cno                                                   # 두 장이 만나는 변 (이 다리 네모의 변 가운데 덩어리 안쪽에 있는 것) = 코너 EP 자리
        cx = rc.map(&:x).sum / 4.0; cy = rc.map(&:y).sum / 4.0
        4.times do |i|
          a = rc[i]; b = rc[(i + 1) % 4]
          mx = (a.x + b.x) / 2.0; my = (a.y + b.y) / 2.0
          v = Geom::Vector3d.new(mx - cx, my - cy, 0)
          next if v.length.to_f < 1.0e-6
          v.length = 10.0 / 25.4
          next unless Geom.point_in_polygon_2D(Geom::Point3d.new(mx + v.x, my + v.y, 0), sp[:poly].map { |q| Geom::Point3d.new(q.x, q.y, 0) }, false)
          view.line_width = 7; view.drawing_color = Sketchup::Color.new(127, 119, 221)
          view.draw(GL_LINES, [a, b])
        end
      end
      true
    rescue StandardError => e
      DabinFurniture.log("ㄱ자 윗면 표시 오류: #{e.class}: #{e.message}")
      false
    end

    def bent_box(faces, t, face, tr, out, ents)
      mm = 1.0 / 25.4
      hz = faces.select { |f| f.valid? && f.normal.transform(t).normalize.z.abs > 0.99 }
      return nil if hz.size < 2
      zof = lambda { |f| f.vertices.first.position.transform(t).z.to_f }
      bot = hz.min_by { |f| zof.call(f) }
      z0 = zof.call(bot); z1 = zof.call(hz.max_by { |f| zof.call(f) })
      poly = bot.outer_loop.vertices.map { |v| q = v.position.transform(t); Geom::Point3d.new(q.x, q.y, 0) }
      n = poly.size
      return nil unless (n == 6 || n == 8) && bot.loops.size == 1
      return :no unless face.is_a?(Sketchup::Face) && z1 - z0 >= 150.0 * mm
      right = Z_AXIS * out
      segs = (0...n).map { |i| [poly[i], poly[(i + 1) % n]] }
      return :no unless segs.all? { |a, b| d = b - a; d.length.to_f > 1.0e-6 && ((d.normalize % out).abs < 0.02 || (d.normalize % right).abs < 0.02) }
      c = face.bounds.center.transform(tr)
      base = Geom::Point3d.new(c.x, c.y, 0)
      par = segs.select { |a, b| ((b - a).normalize % out).abs < 0.02 }.map { |a, b| [(a - base) % out, *[(a - base) % right, (b - base) % right].minmax] }
      bk = par.select { |sv, r0, r1| sv < -100.0 * mm && r0 <= 0.0 && r1 >= 0.0 }.max_by { |q| q[0] }
      return :no unless bk
      dd = -bk[0]
      fr = par.find { |sv, r0, r1| sv.abs < 2.0 * mm && r0 <= 0.0 && r1 >= 0.0 }
      e = 5.0 * mm
      inside = lambda do |a, b|
        next false if b - a < 150.0 * mm
        [[a + e, -e], [b - e, -e], [b - e, -dd + e], [a + e, -dd + e], [(a + b) / 2.0, -dd / 2.0], [a + e, -dd / 2.0], [b - e, -dd / 2.0]].all? do |r, sv|
          Geom.point_in_polygon_2D(base.offset(right, r).offset(out, sv), poly, true)
        end
      end
      # 이 다리가 차지할 길이: 클릭한 앞면의 길이만(코너 자리는 옆 다리가 벽까지 가진다) 또는 뒤(벽) 전체 길이(이 다리가 코너 자리까지 가진다).
      #   상부장은 설정창 ①에서 고른 대로 (up_wall = me → 지금 누른 장이 벽까지). 고르지 않은 쪽은 :alt 에 같이 실어 보내서, 창에서 바꾸면 바로 바뀐다
      cands = ((fr ? [[fr[1], fr[2]]] : []) + [[bk[1], bk[2]]]).select { |a, b| inside.call(a, b) }.uniq { |a, b| [(a / mm).round, (b / mm).round] }
      return :no if cands.empty?
      svs = poly.map { |q| (q - base) % out }
      lens = [(bk[2] - bk[1]) / mm, (svs.max - svs.min) / mm, (out.x.abs >= out.y.abs ? 1 : 0)]      # [이 다리의 벽 쪽 전체 길이, 옆 다리 길이, 두 길이가 같을 때 가릴 표시]
      cands.reverse! if Hub.mode == 'upper' && BoxTool.wall_me?(lens)
      at = lambda { |r, sv, z| q = base.offset(right, r).offset(out, sv); Geom::Point3d.new(q.x, q.y, z) }
      mk = lambda do |a, b|
        pre = { l: bk[1] < a - 100.0 * mm ? { t: :butt, x: 0.0 } : nil, r: bk[2] > b + 100.0 * mm ? { t: :butt, x: 0.0 } : nil }
        if n == 8 && Hub.mode == 'upper' && fr                     # 상부장 ㄷ자: 구석(벽)까지 간 끝도 코너다 (옆 장이 그 앞을 가린다) → 미리보기에 코너 EP 가 보이게
          pre[:l] = { t: :blind, bw: dd / mm } if (a - bk[1]).abs < mm && bk[1] < fr[1] - 100.0 * mm
          pre[:r] = { t: :blind, bw: dd / mm } if (b - bk[2]).abs < mm && bk[2] > fr[2] + 100.0 * mm
        end
        { ents: ents, plan: { origin: at.call(a, -dd, z0), right: right, out: out, w: (b - a) / mm }, h: (z1 - z0) / mm, d: dd / mm, lens: lens,
          wall: (a - bk[1]).abs < mm && (b - bk[2]).abs < mm && (bk[2] - bk[1]) > ((fr ? fr[2] - fr[1] : 0.0) + 50.0 * mm),      # 이 다리가 구석(벽)까지 가는 쪽인가
          pre: pre, split: { poly: poly.map { |q| Geom::Point3d.new(q.x, q.y, z0) }, rect: [at.call(a, 0.0, z0), at.call(b, 0.0, z0), at.call(b, -dd, z0), at.call(a, -dd, z0)], h: z1 - z0 } }
      end
      if n == 8 && Hub.mode == 'upper' && fr                       # 상부장 ㄷ자: 코너가 둘이라, 이 다리의 양 끝을 따로따로 '구석까지 / 옆 장 앞에서'로 읽어 둔다 (설정창 ①에서 고른 조합대로 쓴다)
        el = bk[1] < fr[1] - 100.0 * mm; er = bk[2] > fr[2] + 100.0 * mm
        kind = el && er ? 'mid' : (er ? 'sl' : (el ? 'sr' : nil))      # mid = 가운데 장 · sl = 왼쪽 장(코너가 오른쪽 끝) · sr = 오른쪽 장(코너가 왼쪽 끝)
        if kind
          alts = {}
          [[0, 0], [1, 0], [0, 1], [1, 1]].each do |wl, wr|
            next if (wl == 1 && !el) || (wr == 1 && !er)
            a = wl == 1 ? bk[1] : fr[1]; b = wr == 1 ? bk[2] : fr[2]
            next unless inside.call(a, b)
            alts["#{wl}#{wr}"] = mk.call(a, b)
          end
          b3 = alts[BoxTool.key3(kind)] || alts.values.first
          return b3.merge(alts3: alts, leg3: kind) if b3
        end
      end
      bx = mk.call(*cands[0])
      bx[:alt] = mk.call(*cands[1]) if cands[1] && Hub.mode == 'upper'
      bx
    rescue StandardError => e2
      DabinFurniture.log("ㄱ자 박스 읽기 오류: #{e2.class}: #{e2.message}")
      :no
    end

    # ㄱ자·ㄷ자 덩어리를 다리별 박스로 나눈다: 클릭한 다리 = 박스 하나(이것을 가구로 바꾼다), 나머지 = 박스로 남겨 둔다 (다음에 클릭해서 만든다)
    def split_box(model, box, own_op = true)      # own_op = false 면 부르는 쪽의 작업(되돌리기 한 번) 안에서 한다
      sp = box[:split]
      up = lambda do |ents, pts|
        f = ents.add_face(pts)
        f.reverse! if f.normal.z < 0
        f.pushpull(sp[:h])
      end
      model.start_operation('ㄱ자 박스 나누기', true) if own_op
      ae = model.active_entities
      gone = box[:ents].select(&:valid?)
      ae.erase_entities(gone) unless gone.empty?
      leg = ae.add_group
      up.call(leg.entities, sp[:rect])
      # 나머지 = 덩어리 바닥에서 클릭한 다리를 뺀 것. 모눈으로 잘라 남는 칸만 그린 뒤, 칸 사이 선을 지워 한 면으로 합친다
      pl = box[:plan]; o = pl[:origin]; z0 = sp[:rect][0].z
      loc = lambda { |q| [(q - o) % pl[:right], (q - o) % pl[:out]] }
      lp = sp[:poly].map { |q| loc.call(q) }
      rr = sp[:rect].map { |q| loc.call(q) }
      r0, r1 = rr.map { |q| q[0] }.minmax; s0, s1 = rr.map { |q| q[1] }.minmax
      uniq = lambda { |vals| vals.sort.each_with_object([]) { |v, acc| acc << v if acc.empty? || (v - acc.last).abs > 0.02 } }
      rs = uniq.call(lp.map { |q| q[0] } + [r0, r1]); ss = uniq.call(lp.map { |q| q[1] } + [s0, s1])
      flat = sp[:poly].map { |q| Geom::Point3d.new(q.x, q.y, 0) }
      w3 = lambda { |r, sv| q = o.offset(pl[:right], r).offset(pl[:out], sv); Geom::Point3d.new(q.x, q.y, z0) }
      tmp = ae.add_group
      (0...rs.size - 1).each do |i|
        (0...ss.size - 1).each do |j|
          cr = (rs[i] + rs[i + 1]) / 2.0; cs = (ss[j] + ss[j + 1]) / 2.0
          next if cr > r0 && cr < r1 && cs > s0 && cs < s1
          c3 = w3.call(cr, cs)
          next unless Geom.point_in_polygon_2D(Geom::Point3d.new(c3.x, c3.y, 0), flat, false)
          tmp.entities.add_face(w3.call(rs[i], ss[j]), w3.call(rs[i + 1], ss[j]), w3.call(rs[i + 1], ss[j + 1]), w3.call(rs[i], ss[j + 1]))
        end
      end
      inner = tmp.entities.grep(Sketchup::Edge).select { |e| e.faces.size == 2 }
      tmp.entities.erase_entities(inner) unless inner.empty?
      rests = tmp.entities.grep(Sketchup::Face).map do |f|
        ps = f.outer_loop.vertices.map(&:position)
        n = ps.size                                   # 한 줄 위에 놓인 중간 점은 뺀다 (모눈에서 생긴 점) - 네모는 꼭짓점 4개만 남게
        (0...n).reject { |i| a = ps[i - 1]; b = ps[i]; c = ps[(i + 1) % n]; ((b - a) * (c - b)).length.to_f < 1.0e-6 }.map { |i| ps[i] }
      end
      tmp.erase!
      rest = rests.map { |pts| g = ae.add_group; up.call(g.entities, pts); g.set_attribute(DICT, 'leg', 1); { g: g, pts: pts } }      # 남은 다리 표시: 먼저 만드는 장이 이 박스를 보고 코너를 미리 맞춘다
      model.commit_operation if own_op
      box.merge(ents: [leg], rest: rest, rect: sp[:rect]).reject { |k, _| k == :split }      # rest = 남은 다리 박스들 (하부장은 만들 때 같이 만들어 한 덩어리로 합친다)
    rescue StandardError => e
      model.abort_operation if own_op
      DabinFurniture.log("ㄱ자 박스 나누기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 만들어 둔 하부장 · 아일랜드 · 상부장을 가리켰을 때도 새 박스와 똑같이 윗면을 파랗게 표시한다 (앞면 표시 · '앞 (문)' 글자 대신)
    def top_mark(b)
      return b unless b.is_a?(Hash) && b[:plan].is_a?(Hash) && !b[:hovtop] && !b[:topsel]
      return b unless (b[:edit] && [nil, 'upper'].include?(b[:tab])) || b[:pedit]
      pl = b[:plan]; h = b[:h].to_f
      xy = b[:poly2].is_a?(Array) && b[:poly2].size >= 3 ? b[:poly2] : [[0.0, 0.0], [pl[:w].to_f, 0.0], [pl[:w].to_f, b[:d].to_f], [0.0, b[:d].to_f]]
      pts = xy.map { |x, y| Preview.world(pl, x.to_f, y.to_f, h) }
      tris = pts.size == 4 ? [pts[0], pts[1], pts[2], pts[0], pts[2], pts[3]] : []
      b.merge(hovtop: { loop: pts, tris: tris })
    rescue StandardError
      b
    end

    def onMouseMove(_flags, x, y, view)
      return if @box
      @hover = top_mark(read_box(view, x, y))
      view.tooltip = if !@hover then ''
                     elsif @hover[:split] then "ㄱ자 박스의 이쪽 다리 #{@hover[:plan][:w].round}×#{@hover[:h].round}×#{@hover[:d].round} — 이 면이 앞"
                     elsif @hover[:edit] then "#{{ 'closet' => '붙박이장', 'shoe' => '신발장', 'vanity' => '화장대', 'tall' => '키큰장', 'upper' => '상부장' }[@hover[:tab]] || '하부장'} #{@hover[:plan][:w].round}×#{@hover[:h].round}×#{@hover[:d].round} — 클릭하면 고칩니다"
                     else "박스 #{@hover[:plan][:w].round}×#{@hover[:h].round}×#{@hover[:d].round} — 이 면이 앞"
                     end
      view.invalidate
    end

    def onLButtonDown(_flags, x, y, view)
      if @box
        # 박스를 고른 뒤의 클릭 = 후드 자리 정하기 (후드를 골랐을 때만). 클릭한 곳에서 가장 가까운 자리로 옮긴다
        return unless DabinFurniture.hood != 'none'
        pl = @box[:plan]
        ray = view.pickray(x, y)
        pt = Geom.intersect_line_plane(ray, [Preview.world(pl, 0, @box[:d], 0), pl[:out]])
        return UI.beep unless pt
        sx = ((pt - pl[:origin]) % pl[:right]) * 25.4
        best = nil
        o = opts
        13.times do |k|
          o[:hood_k] = k
          hb = Parts.upper(o, pl[:w]).find { |q| q[0] == '후드 본체' }
          break unless hb
          d = ((hb[2] + hb[3]) / 2.0 - sx).abs
          best = [d, k] if best.nil? || d < best[0]
          break if k >= Parts.meta[:n]
        end
        return UI.beep unless best
        @hood_k = best[1]
        changed
        return
      end
      box = read_box(view, x, y)
      unless box
        DabinFurniture.log("박스 고르기: 클릭했지만 박스를 못 읽음 (탭 #{Hub.mode})")
        UI.beep
        Sketchup.status_text = %w[lower island upper].include?(Hub.mode) ? '상부장·하부장·아일랜드는 박스의 윗면을 클릭해 주세요 (앞면으로는 인식하지 않습니다).' : '네모 박스(그룹이나 그냥 그린 상자)의 앞면을 클릭해 주세요. 가로·높이 150, 깊이 100 이상이어야 합니다.'
        return
      end
      if false && box[:split] && Hub.mode != 'lower'    # (이제 클릭만으로는 어느 탭도 나누지 않는다 — 만들기를 누를 때 나눈다. 클릭만 하고 그만두면 박스가 그대로 남게)  예전: ㄱ자·ㄷ자 덩어리: 하부장은 클릭만으로는 나누지 않는다 (만들기를 누를 때 한 번에 만든다). 다른 탭은 다리별 박스로 나누고 클릭한 다리를 가구로 바꾼다
        box = split_box(view.model, box)
        unless box
          UI.beep
          Sketchup.status_text = 'ㄱ자 박스를 나누지 못했습니다. 다리별로 따로 박스를 그려 주세요.'
          return
        end
      end
      Sketchup.write_default(DICT, 'plan_from', Hub.mode) if box[:poly2] && %w[lower island].include?(Hub.mode)      # 도안을 끝내면 이 탭으로 돌아간다
      Sketchup.write_default(DICT, 'hub_tab', 'plan') if box[:poly2]         # 윗면 모양으로 읽은 박스는 도안 탭으로 연다
      Sketchup.write_default(DICT, 'hub_tab', 'lower') if box[:pendleg]      # 하부장 세트 안의 아직 안 만든 다리: 하부장 탭으로 만든다
      if box[:edit] && box[:tab]      # 만들어 둔 붙박이장·화장대·키큰장·상부장을 클릭했다: 만들 때의 설정을 불러와 그 탭으로 연다
        DabinFurniture.load_snap(box)
      elsif box[:edit]         # 만들어 둔 하부장을 클릭했다: 그 하부장의 설정을 불러와 하부장 탭으로 연다
        Lower.load_cfg(box[:cfg])
        Sketchup.write_default(DICT, 'hub_tab', box[:cfg].is_a?(Hash) && box[:cfg]['isl'].is_a?(Hash) ? 'island' : 'lower')
        Sketchup.status_text = '하부장 고치기: 이 하부장은 설정이 저장되기 전에 만든 것이라 칸 종류만 불러왔습니다 (칸 폭·싱크볼 등은 다시 정해 주세요).' if box[:old]
      elsif Hub.respond_to?(:fresh!)      # 새 박스를 처음 인식했다: 앞 가구의 구성을 이어 쓰지 않고 기본 구성으로 채운다
        Hub.fresh!
      end
      route(box, view)
    end

    # 설정창에서 값이 바뀌었다
    def changed
      Panel.push(self)
      (@view || Sketchup.active_model.active_view).invalidate
    end

    def box_w
      @box ? @box[:plan][:w] : 1200.0
    end

    def step_doors(by)
      return unless @box
      # 후드가 있으면 후드 칸의 문은 빼고, 나머지 문의 짝수를 바꾼다
      cur = @doors || 1
      if DabinFurniture.hood != 'none'
        Parts.upper(opts, box_w)
        cur = Parts.meta[:n] if Parts.meta[:k]
      end
      n = [[cur + by, 1].max, 12].min
      Sketchup.write_default(DICT, 'doors', n.to_f)
      Panel.set_doors(n)
      changed
    end

    # 후드 자리를 문 한 짝씩 옮긴다 (by = +1 오른쪽, -1 왼쪽)
    def step_hood(by)
      return unless @box && DabinFurniture.hood != 'none'
      Parts.upper(opts, box_w)
      m = Parts.meta
      return if m[:k].nil?
      @hood_k = [[m[:k] + by, 0].max, m[:n]].min
      changed
    end

    def onKeyDown(key, _repeat, _flags, view)
      return unless @box
      if key == VK_LEFT
        step_doors(-1)
      elsif key == VK_RIGHT
        step_doors(1)
      elsif key == VK_UP
        step_hood(1)
      elsif key == VK_DOWN
        step_hood(-1)
      else
        return
      end
      true
    end

    def onReturn(view)
      commit if @box
    end

    def onCancel(reason, view)
      DabinFurniture.log("박스 고르기: 취소 신호 #{reason} (0 = Esc · 1 = 도구 다시 · 2 = 되돌리기)")
      cancel
    end

    def closed
      cancel if @box && !@gone
    end

    def cancel
      @hood_k = nil
      @box = nil
      Hub.box = nil
      Panel.close
      help
      Sketchup.active_model.active_view.invalidate
      Hub.idle unless @gone
    end

    # 박스를 가구로 바꾼다
    def commit
      return unless @box
      model = Sketchup.active_model
      o = opts
      plan = @box[:plan]
      model.start_operation('박스를 상부장으로', true)
      begin
        _g, parts = Builder.build(model, plan, plan[:w], o)
        gone = @box[:ents].select { |e| e.valid? }
        model.active_entities.erase_entities(gone) unless gone.empty?
        model.commit_operation
        DabinFurniture.log("박스→상부장: #{DabinFurniture.label(plan[:w], o)} | 부재 #{parts.size} (문 #{parts.count { |q| q[1] == :door }}짝)")
      rescue StandardError => e
        model.abort_operation
        DabinFurniture.log("박스→상부장 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
        UI.messagebox("가구로 바꾸지 못했습니다.\n#{e.message}")
      end
      @box = nil
      Hub.box = nil
      Panel.close
      help
      model.active_view.invalidate
      Hub.idle unless @gone
    end

    def getExtents
      bb = Geom::BoundingBox.new
      b = @box || @hover
      if b
        pl = b[:plan]
        [[0, 0, -100], [pl[:w], b[:d], b[:h]]].each { |q| bb.add(Preview.world(pl, *q)) }
      end
      bb
    end

    def draw(view)
      if @box
        @doors = Preview.draw(view, @box[:plan], opts)
        help
      elsif @hover
        # 올려놓은 박스: 테두리와, 앞으로 볼 면을 파랗게 표시
        pl = @hover[:plan]; w = pl[:w]; d = @hover[:d]; h = @hover[:h]
        if @hover[:topsel]         # 상부장: 윗면으로 인식 — 가리킨 윗면 전체를 파랗게 칠하고, 문이 달릴 쪽(벽 반대쪽) 변을 굵게 표시한다
          up = Geom::Vector3d.new(0, 0, 2.0 / 25.4)
          unless BoxTool.draw_corner_top(view, @hover)                 # ㄱ자 박스면 장별로 색을 나눠 칠한다 (아니면 전체를 파랗게)
            view.drawing_color = Sketchup::Color.new(40, 110, 230, 70)
            view.draw(GL_TRIANGLES, @hover[:topsel][:tris].map { |q| q + up })
            view.line_stipple = ''
            view.line_width = 3
            view.drawing_color = Sketchup::Color.new(30, 90, 200)
            view.draw(GL_LINE_LOOP, @hover[:topsel][:loop].map { |q| q + up })
          end
          view.line_stipple = ''
          view.drawing_color = Sketchup::Color.new(30, 90, 200)
          # (앞쪽 굵은 선과 '윗면 인식' 글자는 뺐다 — 색만으로 표시한다)
          return
        end
        if @hover[:hovtop]         # 하부장 · 아일랜드: 상부장과 같은 모습으로 — 인식한 윗면을 파랗게 칠하고 테두리를 두른다 (글자 없음)
          up2 = Geom::Vector3d.new(0, 0, 2.0 / 25.4)
          view.drawing_color = Sketchup::Color.new(40, 110, 230, 70)
          view.draw(GL_TRIANGLES, @hover[:hovtop][:tris].map { |q| q + up2 })
          view.line_stipple = ''
          view.line_width = 3
          view.drawing_color = Sketchup::Color.new(30, 90, 200)
          view.draw(GL_LINE_LOOP, @hover[:hovtop][:loop].map { |q| q + up2 })
          return
        end
        if @hover[:poly2]          # 도안 탭: 윗면 모양 그대로 테두리를 표시한다
          top = @hover[:poly2].map { |x, y| Preview.world(pl, x, y, h + 2.0) }
          view.line_stipple = ''
          view.line_width = 4
          view.drawing_color = Sketchup::Color.new(30, 90, 200)
          view.draw(GL_LINE_LOOP, top)
          cx = @hover[:poly2].sum { |q| q[0] } / @hover[:poly2].size; cy = @hover[:poly2].sum { |q| q[1] } / @hover[:poly2].size
          sc = view.screen_coords(Preview.world(pl, cx, cy, h + 2.0))
          begin
            view.draw_text(Geom::Point3d.new(sc.x - 60, sc.y - 8, 0), '이 모양으로 도안 열기 (클릭)', color: Sketchup::Color.new(30, 90, 200), size: 13, bold: true)
          rescue StandardError
            view.draw_text(Geom::Point3d.new(sc.x - 60, sc.y - 8, 0), '이 모양으로 도안 열기 (클릭)')
          end
          return
        end
        fx0, fx1 = @hover[:show] || [0.0, w]                        # 먼저 만든 가구가 앞을 가린 쪽은 그 가구 앞에서부터만 표시한다
        front = [[fx0, 0], [fx1, 0], [fx1, h], [fx0, h]].map { |x, z| Preview.world(pl, x, d, z) }
        view.drawing_color = Sketchup::Color.new(40, 110, 230, 70)
        view.draw(GL_POLYGON, front)
        view.line_width = 3
        view.drawing_color = Sketchup::Color.new(30, 90, 200)
        view.draw(GL_LINE_LOOP, front)
        sc = view.screen_coords(Preview.world(pl, (fx0 + fx1) / 2.0, d, h / 2.0))
        begin
          view.draw_text(Geom::Point3d.new(sc.x - 20, sc.y - 8, 0), (@hover[:label] || '앞 (문)'), color: Sketchup::Color.new(30, 90, 200), size: 13, bold: true)
        rescue StandardError
          view.draw_text(Geom::Point3d.new(sc.x - 20, sc.y - 8, 0), '앞 (문)')
        end
      end
    end
  end

  # ---------------------------------------------------------------
  # 도구: 시작점 클릭 → 가로 끝 클릭 (또는 숫자 입력)
  # ---------------------------------------------------------------
  class UpperTool
    @@cursor = nil unless defined?(@@cursor)

    def activate
      @ip = Sketchup::InputPoint.new
      @ip1 = Sketchup::InputPoint.new
      reset
      help
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        File.exist?(ic) ? UI.create_cursor(ic, 1, 1) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    def reset
      @p0 = nil
      @out = nil
      @plan = nil
    end

    def deactivate(view)
      view.invalidate
    end

    def resume(view)
      help
      view.invalidate
    end

    def help
      Sketchup.status_text = if @p0
                               '상부장: 가로 끝을 클릭하거나, 가로 치수를 숫자로 입력하세요. | Shift = 축 고정 | Esc = 다시'
                             else
                               '상부장: 벽에서 시작점(상부장 아래쪽 한쪽 끝)을 클릭하세요.'
                             end
      Sketchup.vcb_label = '가로'
      Sketchup.vcb_value = @plan ? "#{@plan[:w].round}mm" : ''
    end

    def enableVCB?
      true
    end

    def onCancel(_reason, view)
      view.lock_inference
      reset
      help
      view.invalidate
    end

    def onKeyDown(key, _repeat, _flags, view)
      return unless key == CONSTRAIN_MODIFIER_KEY && @p0 && @ip.valid?
      view.lock_inference(@ip, @ip1)
      true
    end

    def onKeyUp(key, _repeat, _flags, view)
      view.lock_inference if key == CONSTRAIN_MODIFIER_KEY
    end

    # 첫 점을 찍은 면에서 벽의 방향(방 쪽)을 읽는다. 선 면이 아니면 nil
    def wall_out(view)
      face = @ip.face
      return nil unless face
      n = face.normal.transform(@ip.transformation)
      return nil if n.length.to_f < 1.0e-9
      n.normalize!
      return nil if n.z.to_f.abs > 0.3
      n = Geom::Vector3d.new(n.x, n.y, 0)
      n.normalize!
      n.reverse! if (n % (view.camera.eye - @ip.position)) < 0
      n
    end

    # 지금 마우스 자리(또는 입력한 가로)로 놓일 자리를 계산
    def plan_for(view, pt, width_mm = nil)
      out = @out
      unless out
        # 벽을 못 읽었으면: 끄는 방향과 직각이고 보는 쪽을 향한 방향을 방 쪽으로 본다
        v = pt - @p0
        v = Geom::Vector3d.new(v.x, v.y, 0)
        return nil if v.length.to_f < 10.0 * MM
        v.normalize!
        out = Geom::Vector3d.new(-v.y, v.x, 0)
        out.reverse! if (out % (view.camera.eye - @p0)) < 0
      end
      right = Z_AXIS * out            # 앞(방 쪽)에서 벽을 볼 때의 오른쪽
      s = (pt - @p0) % right
      w = width_mm ? width_mm * MM : s.abs
      w = (w * 25.4 / 10.0).round * 10.0 * MM unless width_mm     # 마우스로는 10 단위
      return nil if w < 150.0 * MM
      dir = s >= 0 ? 1.0 : -1.0
      dir = @last_dir || 1.0 if width_mm && s.abs < 1.0 * MM
      @last_dir = dir
      origin = dir > 0 ? @p0 : @p0.offset(right, -w)
      { origin: origin, right: right, out: out, w: w * 25.4 }
    end

    def onMouseMove(_flags, x, y, view)
      @p0 ? @ip.pick(view, x, y, @ip1) : @ip.pick(view, x, y)
      view.tooltip = @ip.tooltip
      @plan = @p0 && @ip.valid? ? plan_for(view, @ip.position) : nil
      Sketchup.vcb_value = "#{@plan[:w].round}mm" if @plan
      view.tooltip = DabinFurniture.label(@plan[:w]) if @plan
      view.invalidate
    end

    def onUserText(text, view)
      return UI.beep unless @p0
      v = text.to_s.gsub(/[^0-9.]/, '').to_f
      return UI.beep if v < 150.0 || v > 6000.0
      plan = plan_for(view, @ip.valid? ? @ip.position : @p0, v)
      return UI.beep unless plan
      place(view, plan)
    end

    def world(plan, x, d, z)
      Preview.world(plan, x, d, z)
    end

    def getExtents
      bb = Geom::BoundingBox.new
      bb.add(@p0) if @p0
      bb.add(@ip.position) if @ip && @ip.valid?
      if @plan
        o = DabinFurniture.opts
        [[0, 0, -o[:drop]], [@plan[:w], o[:d], o[:h]]].each { |q| bb.add(world(@plan, *q)) }
      end
      bb
    end

    def draw(view)
      @ip.draw(view) if @ip.valid? && @ip.display?
      return unless @plan
      Preview.draw(view, @plan, DabinFurniture.opts)
    end

    def place(view, plan)
      model = view.model
      model.start_operation('상부장 넣기', true)
      begin
        _g, parts = Builder.build(model, plan, plan[:w])
        model.commit_operation
        DabinFurniture.log("넣기: #{DabinFurniture.label(plan[:w])} | 부재 #{parts.size} (문 #{parts.count { |q| q[1] == :door }}짝) | 벽 #{@out ? '읽음' : '못 읽어 끄는 방향으로'}")
      rescue StandardError => e
        model.abort_operation
        DabinFurniture.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
        UI.messagebox("상부장을 넣지 못했습니다.\n#{e.message}")
      end
      view.lock_inference
      reset
      help
      view.invalidate
    end

    def onLButtonDown(_flags, x, y, view)
      @p0 ? @ip.pick(view, x, y, @ip1) : @ip.pick(view, x, y)
      return UI.beep unless @ip.valid?
      unless @p0
        @p0 = @ip.position
        @out = wall_out(view)
        @ip1.copy!(@ip)
        help
        view.invalidate
        return
      end
      plan = plan_for(view, @ip.position)
      unless plan
        UI.beep
        Sketchup.status_text = '가로가 너무 짧습니다 (150 이상). 끝점을 다시 클릭하거나 숫자를 입력하세요.'
        return
      end
      place(view, plan)
    end
  end

  # ---------------------------------------------------------------
  # 설정창
  # ---------------------------------------------------------------
  module Panel
    def self.num(v)
      v.round(1).to_s.sub(/\.0$/, '')
    end

    def self.icon_data
      f = File.join(File.dirname(__FILE__), 'icon.png')
      File.exist?(f) ? 'data:image/png;base64,' + Base64.strict_encode64(File.binread(f)) : ''
    rescue StandardError
      ''
    end

    # live = 박스 모드(바꿀 때마다 바로 미리보기). bw·bh·bd = 박스 크기
    def self.html(live = false, bw = 1200.0, bh = nil, bd = nil)
      vals = DabinFurniture.fields.keys.map { |k| "#{k}:#{num(DabinFurniture.get(k))}" }.join(',')
      rows = lambda do |keys|
        keys.map { |k| "<div class=\"row2\"><label>#{DabinFurniture.fields[k][0]}</label><div class=\"num\"><input id=\"#{k}\" type=\"number\"><i>#{{ 'doors' => '짝', 'shelves' => '단' }[k] || 'mm'}</i></div></div>" }.join
      end
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none}
.head{display:flex;align-items:center;gap:10px;padding:12px 16px;background:#fff;border-bottom:1px solid #dde2ea}
.head img{width:30px;height:30px}.head b{font-size:15px}.head span{font-size:12px;color:#7a8494;margin-left:auto}
.wrap{display:flex;gap:14px;padding:14px 16px 0}
.form{width:300px}
.row{margin-bottom:10px}
label{display:block;font-size:12px;color:#5d6877;margin-bottom:4px;font-weight:bold}
.seg{display:flex;background:#e3e7ee;border-radius:9px;padding:3px;gap:3px}
.seg button{flex:1;border:0;background:transparent;border-radius:7px;padding:7px 0;font-size:13px;font-family:inherit;color:#4a5564;cursor:pointer;white-space:nowrap}
.seg button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.grid{display:grid;grid-template-columns:1fr 1fr;gap:6px 10px;margin-bottom:10px}
.row2 label{font-weight:normal;margin-bottom:2px}
.num{display:flex;align-items:center;background:#fff;border:1px solid #cfd5df;border-radius:8px;padding:0 8px}
.num input{flex:1;width:10px;border:0;outline:0;font-size:14px;font-family:inherit;padding:6px 0;text-align:right;background:transparent}
.num i{font-style:normal;font-size:11px;color:#8a94a3;margin-left:4px}
.chk{display:flex;gap:14px;font-size:13px;margin:6px 2px 0}
.chk label{display:flex;align-items:center;gap:5px;font-weight:normal;font-size:13px;color:#1f2733;margin:0}
.view{flex:1;background:#fff;border:1px solid #dde2ea;border-radius:12px;text-align:center;padding-bottom:8px}
.cap{font-size:12px;color:#7a8494;margin:9px 0 0}
.more{font-size:12px;color:#1857c2;cursor:pointer;margin:0 2px 8px}
.note{font-size:12px;color:#7a8494;line-height:1.6;margin:4px 0 0}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:12px 16px 14px}
.foot button{min-width:92px;font-family:inherit;font-size:14px;padding:9px 0;border-radius:9px;border:1px solid #cfd5df;background:#fff;color:#3c4654;cursor:pointer}
.foot button.ok{background:#1f66d1;border-color:#1f66d1;color:#fff;font-weight:bold}
</style></head><body>
#{Hub.tabs_html('upper')}
<div class="head"><img src="#{icon_data}"><b>가구 · 상부장</b><span>#{live ? "박스 #{bw.round} × #{bh.round} × #{bd.round} · ← → 문 짝수" : '예시 크기 — 박스 앞면을 클릭하면 그 자리에 만듭니다'}</span></div>
<div class="wrap">
  <div class="form">
    <div class="row"><label>몰딩</label><div class="seg" id="mould"></div></div>
    <div class="row"><label>옆 마감</label><div class="seg" id="ep"></div>
      <div class="chk" id="epside"><label><input type="checkbox" id="ep_l">왼쪽에 EP</label><label><input type="checkbox" id="ep_r">오른쪽에 EP</label></div></div>
    <div class="row"><label>후드</label><div class="seg" id="hood"></div><div class="note" id="hoodnote" style="display:none">후드 자리: ↑ ↓ 키로 문 한 짝씩 옮깁니다 (박스 앞면 클릭도 됩니다). 나머지 문은 모두 같은 폭으로 나뉩니다.</div></div>
    <div class="grid">#{rows.call(%w[h d doors gap drop mh fl fr shelves])}</div>
    <div class="more" onclick="var m=document.getElementById('morebox');m.style.display=m.style.display=='none'?'grid':'none';">두께 바꾸기 (통 · 문 · EP) ▾</div>
    <div class="grid" id="morebox" style="display:none">#{rows.call(%w[t door_t ep_t])}</div>
    <div class="note">#{live ? '가로·높이·깊이는 박스 크기 그대로입니다. 바꿀 때마다 박스에 미리보기가 바뀝니다.' : '가로는 벽에서 두 점을 찍어 정합니다 (숫자 입력도 됩니다).'}</div>
  </div>
  <div class="view">
    <div class="cap">앞에서 본 모습 #{live ? '' : '(가로 1200 예시)'}</div>
    <svg id="front" width="330" height="250" viewBox="0 0 330 250"></svg>
    <div class="cap">위에서 본 모습 · 아래가 방 쪽</div>
    <svg id="top" width="330" height="120" viewBox="0 0 330 120"></svg>
  </div>
</div>
<div class="foot"><button onclick="sketchup.cancel()">취소</button><button class="ok" onclick="ok()">#{live ? '만들기' : '확인'}</button></div>
<script>
var LIVE=#{live ? 'true' : 'false'},BW=#{num(bw)},BH=#{bh ? num(bh) : 0},BD=#{bd ? num(bd) : 0};
var v={#{vals}},hood='#{DabinFurniture.hood}',mould='#{DabinFurniture.mould}',ep='#{DabinFurniture.ep_mode}',epl=#{DabinFurniture.flag('ep_l', false)},epr=#{DabinFurniture.flag('ep_r', false)};
function el(id){return document.getElementById(id);}
function seg(id,items,sel,fn){
  var h='';items.forEach(function(it){h+='<button data-k="'+it[0]+'" class="'+(it[0]==sel?'on':'')+'">'+it[1]+'</button>';});
  el(id).innerHTML=h;
  Array.prototype.forEach.call(el(id).children,function(b){b.onclick=function(){fn(b.getAttribute('data-k'));};});
}
var COL={door:['#dfe8f8','#1f5fc4'],mould:['#fde2c4','#d8690a'],filler:['#fde2c4','#d8690a'],ep:['#e6defa','#6a46b4'],body:['#f3f4f6','#8a94a3'],shelf:['#f3f4f6','#b3bac6'],
  hood:['#cfd3d9','#59616e'],hood_dark:['#59616e','#3c424c'],hood_light:['#ffe9b0','#e0a52a']};
var PARTS=[],PW=1200,PH=700;
// 루비가 계산한 부재를 받아 그린다 (계산은 루비 한 곳에서만 한다)
function setParts(p,w,h){PARTS=p;PW=w;PH=h;draw();}
function draw(){
  var W=PW,p=PARTS,o='',H=PH,k=Math.min(290/W,190/(H+v.drop)),ox=20,oy=30;
  var fo=(mould=='in'||hood!='none')?0.72:1;
  if(!p||!p.length){el('front').innerHTML='<text x="165" y="120" font-size="13" fill="#c0392b" text-anchor="middle">이 치수로는 만들 수 없습니다</text>';el('top').innerHTML='';return;}
  o+='<rect x="0" y="0" width="330" height="'+(oy)+'" fill="#dfe3e9"/><text x="6" y="19" font-size="11" fill="#7a8494">천장 쪽</text>';
  var order=['body','shelf','hood','hood_dark','hood_light','mould','ep','filler','door'];
  order.forEach(function(kind){p.forEach(function(q){if(q[0]!=kind)return;
    if(false){o+='<rect x="'+(ox+q[1]*k)+'" y="'+(oy+(H-q[6])*k)+'" width="'+((q[2]-q[1])*k)+'" height="'+((q[6]-q[5])*k)+'" fill="#fde2c4" stroke="#d8690a" stroke-width="1" stroke-dasharray="4 3"/>';return;}
    o+='<rect x="'+(ox+q[1]*k)+'" y="'+(oy+(H-q[6])*k)+'" width="'+((q[2]-q[1])*k)+'" height="'+((q[6]-q[5])*k)+'" fill="'+COL[kind][0]+'" fill-opacity="'+(kind=='door'?fo:1)+'" stroke="'+COL[kind][1]+'" stroke-width="'+(kind=='door'?1.4:1)+'"/>';});});
  var dsl=p.filter(function(q){return q[0]=='door';});
  dsl.forEach(function(q){o+='<text x="'+(ox+(q[1]+q[2])/2*k)+'" y="'+(oy+(H-(q[5]+q[6])/2)*k+4)+'" font-size="11" font-weight="bold" fill="#1f5fc4" text-anchor="middle">'+(Math.round((q[2]-q[1])*10)/10)+'</text>';});
  var y1=oy+(H+v.drop)*k+14;
  o+='<text x="165" y="'+(y1+6)+'" font-size="11" fill="#5d6877" text-anchor="middle"><tspan fill="#1f5fc4">■ 문</tspan>  <tspan fill="#d8690a">■ 몰딩·목대</tspan>  <tspan fill="#6a46b4">■ EP</tspan>  <tspan fill="#8a94a3">■ 통</tspan></text>';
  if(dsl.length)o+='<text x="165" y="'+(y1+22)+'" font-size="12" font-weight="bold" fill="#c0392b" text-anchor="middle">문 '+dsl.length+'짝 · 한 짝 폭 '+(Math.round((dsl[0][2]-dsl[0][1])*10)/10)+' · 틈 '+v.gap+'</text>';
  el('front').innerHTML=o;
  var dmax=Math.max.apply(null,p.map(function(q){return q[4];})),t='',kt=Math.min(290/W,80/dmax),ty=14;
  t+='<rect x="0" y="0" width="330" height="'+ty+'" fill="#c9ced6"/><text x="6" y="11" font-size="10" fill="#5d6877">벽</text>';
  ['body','hood','ep','mould','filler','door'].forEach(function(kind){p.forEach(function(q){if(q[0]!=kind)return;if((kind=='body'||kind=='hood')&&q[6]-q[5]<60)return;
    t+='<rect x="'+(ox+q[1]*kt)+'" y="'+(ty+q[3]*kt)+'" width="'+((q[2]-q[1])*kt)+'" height="'+Math.max((q[4]-q[3])*kt,1.5)+'" fill="'+COL[kind][0]+'" stroke="'+COL[kind][1]+'" stroke-width="1"/>';});});
  el('top').innerHTML=t;
}
function load(){
  seg('mould',[['none','무몰딩'],['in','속몰딩'],['surround','서라운딩']],mould,function(k){mould=k;load();});
  seg('ep',[['cover','문이 EP 덮음'],['show','EP 보임'],['none','EP 없음']],ep,function(k){ep=k;load();});
  seg('hood',[['none','없음'],['hide600','하이드 600'],['hide900','하이드 900']],hood,function(k){hood=k;load();});
  el('hoodnote').style.display=(hood!='none'&&LIVE)?'block':'none';
  el('epside').style.display=ep=='none'?'none':'flex';
  el('ep_l').checked=epl;el('ep_r').checked=epr;
  Object.keys(v).forEach(function(k){if(el(k)&&document.activeElement!=el(k))el(k).value=v[k];});
  el('mh').disabled=mould=='none';
  if(LIVE){['h','d'].forEach(function(k){el(k).parentNode.parentNode.style.display='none';});}
  send();
}
Object.keys(v).forEach(function(k){if(!el(k))return;el(k).oninput=function(){var n=parseFloat(el(k).value);if(!isNaN(n)){v[k]=n;send();}};});
el('ep_l').onchange=function(){epl=el('ep_l').checked;send();};el('ep_r').onchange=function(){epr=el('ep_r').checked;send();};
if(LIVE){v.h=BH;v.d=BD;}
function send(){sketchup.change(JSON.stringify(v),mould,ep,epl?1:0,epr?1:0,hood);}
function setDoors(n){v.doors=n;if(el('doors'))el('doors').value=n;}
var SENT=false;function ok(){if(SENT)return;SENT=true;sketchup.apply(JSON.stringify(v),mould,ep,epl?1:0,epr?1:0,hood);setTimeout(function(){SENT=false;},1500);}
document.addEventListener('keydown',function(e){if(e.key=='Enter'){e.preventDefault();if(!e.repeat)ok();}if(e.key=='Escape'){sketchup.cancel();}
  if(LIVE&&(e.key=='ArrowLeft'||e.key=='ArrowRight')&&e.target.tagName!='INPUT'){sketchup.step(e.key=='ArrowLeft'?-1:1);e.preventDefault();}
  if(LIVE&&(e.key=='ArrowUp'||e.key=='ArrowDown')&&e.target.tagName!='INPUT'){sketchup.hoodstep(e.key=='ArrowUp'?1:-1);e.preventDefault();}});
load();
</script></body></html>
      HTML
    end

    # skip = 저장하지 않을 칸 (박스 모드에서는 높이·깊이가 박스 크기라 기본값을 덮어쓰지 않는다)
    def self.store(json, mould, ep, epl, epr, skip = [], hood = nil)
      require 'json'
      vals = begin
        JSON.parse(json.to_s)
      rescue StandardError
        {}
      end
      DabinFurniture.fields.each do |k, f|
        next if skip.include?(k)
        n = vals[k].to_f
        Sketchup.write_default(DICT, k, n) if vals.key?(k) && n >= f[2] && n <= f[3]
      end
      Sketchup.write_default(DICT, 'mould', mould.to_s) if %w[none in surround].include?(mould.to_s)
      Sketchup.write_default(DICT, 'ep_mode', ep.to_s) if %w[show cover none].include?(ep.to_s)
      Sketchup.write_default(DICT, 'ep_l', epl.to_i == 1 ? 1 : 0)
      Sketchup.write_default(DICT, 'ep_r', epr.to_i == 1 ? 1 : 0)
      Sketchup.write_default(DICT, 'hood', hood.to_s) if %w[none hide600 hide900].include?(hood.to_s)
    end

    # 지금 설정으로 부재를 계산해 설정창 그림에 보낸다 (경첩은 그림에서 뺀다)
    def self.push(tool = nil)
      return unless @dlg && @dlg.visible?
      require 'json'
      o = tool ? tool.opts : DabinFurniture.opts
      w = tool ? tool.box_w : 1200.0
      parts = Parts.upper(o, w)
                   .map { |q| [q[1].to_s] + q[2, 6].map { |n| n.round(1) } }
      @dlg.execute_script("setParts(#{parts.to_json},#{w.round(1)},#{o[:h].round(1)})")
    rescue StandardError => e
      DabinFurniture.log("설정창 그림 오류: #{e.class}: #{e.message}")
    end

    def self.close
      Hub.keep(@dlg) if defined?(Hub)
      DabinFurniture::Hub.shut(@dlg)
    rescue StandardError
      nil
    end

    # 박스 모드에서 방향키로 문 짝수를 바꿨을 때 설정창 숫자도 맞춘다
    def self.set_doors(n)
      @dlg.execute_script("setDoors(#{n.to_i})") if @dlg && @dlg.visible?
    rescue StandardError
      nil
    end

    # tool 이 있으면 박스 모드: 바꿀 때마다 tool 에 알리고, 만들기를 누르면 tool 이 박스를 가구로 바꾼다
    def self.show(tool = nil, bw = 1200.0, bh = nil, bd = nil)
      close
      @dlg = DabinFurniture::Hub.dialog(dialog_title: '가구', preferences_key: 'DabinFurniturePanel3',
                                width: 720, height: 760, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
      dlg = @dlg
      dlg.add_action_callback('change') do |_ctx, json, mould, ep, epl, epr, hood|
        store(json, mould, ep, epl, epr, tool ? %w[h d] : [], hood)
        tool ? tool.changed : push(nil)
      end
      dlg.add_action_callback('tab') { |_ctx, t| Hub.switch(t) }
      dlg.add_action_callback('space') { |_ctx| Hub.space }      # 설정창에서 스페이스를 눌러도 선택 도구로 간다
      dlg.add_action_callback('step') { |_ctx, by| tool.step_doors(by.to_i) if tool }
      dlg.add_action_callback('hoodstep') { |_ctx, by| tool.step_hood(by.to_i) if tool }
      dlg.add_action_callback('apply') do |_ctx, json, mould, ep, epl, epr, hood|
        store(json, mould, ep, epl, epr, tool ? %w[h d] : [], hood)
        if tool
          tool.commit
        else
          dlg.close
          Sketchup.active_model.select_tool(UpperTool.new)
        end
      end
      dlg.add_action_callback('cancel') do |_ctx|
        tool ? tool.cancel : dlg.close
      end
      dlg.set_html(tool ? html(true, bw, bh, bd) : html)
      dlg.set_on_closed { tool.closed } if tool      # 창을 X 로 닫으면 고르기를 취소한다
      DabinFurniture::Hub.present(dlg)
    end
  end

  def self.start
    Panel.show
  rescue StandardError => e
    log("설정창 오류: #{e.class}: #{e.message}")
    UI.messagebox("설정창을 열지 못했습니다.\n#{e.message}")
  end

  # 문 사이 틈 기본값을 3 → 4 로 (예전에 저장된 3 을 한 번만 4 로 바꾼다)
  if Sketchup.read_default(DICT, 'gap_mig4', 0).to_i.zero?
    Sketchup.write_default(DICT, 'gap', 4.0)
    Sketchup.write_default(DICT, 'gap_mig4', 1)
  end
  load File.join(File.dirname(__FILE__), 'lower.rb')   # 하부장 (백판 옵션)
  load File.join(File.dirname(__FILE__), 'tall.rb')    # 주방 키큰장(기능장) + 탭 (앞 마감 맞춤 · 레일 앞 마감판 · 코너 콘센트 다시 · ㅁ자 테두리(찬넬 위부터) · 속몰딩 · 밝은 기본색 · 서랍 찬넬 · 레일 선반 · 콘센트 · 푸시문 틈 3 · EP 냉장고장 선 · 홈바장(우드 칸 + 안쪽 플랩장) · 옆 키큰장 인식 · 유리장(통 유리문 · F자 일체형 손잡이 · 프레임 색 원래대로 · 홈바 쿠스코 ZC-C90 3구 브라운 · 문·EP 앞 모서리 R1.5 · 틈 4 · 통 윗면 냉장고장처럼 · 페인트통 한 번 · 문 두 짝마다 칸막이) · 문 짝수 자동/← →)
  load File.join(File.dirname(__FILE__), 'closet.rb')  # 붙박이장 탭 (통마다 안쪽 구성 · 이케아 빌스브로 / 일체형 손잡이 · 위 몰딩 3종 · 좌대 20 보임 · 문 숨기기 · 빌스브로 120 화이트(모서리 둥글게) · 일체형 손잡이 한 번 더(오른쪽 문에만) · 검정 옷봉 + 브래킷) · 목찬넬을 냉장고 손잡이 홈 선에 맞춤 · 손잡이 3가지: 빌스브로 120 · 젤라 7717 · 손잡이 2가지(빌스브로 120 · 젤라 7717 · 오른쪽 문에만) · 반통 · 노출 서랍(한 단 295 · 손잡이 가로 · 미리보기)
  load File.join(File.dirname(__FILE__), 'upper.rb')   # 상부장 탭 (붙박이장과 같은 통 방식 · 선반 · 후드(하츠 IB60S-HZ(D)) · 몰딩 · EP · 후드 통 밑판 막기 · 후드 좌우 위치 · ㄱ자·ㄷ자 코너 자동(통끼리 바로 붙고 문 면에 휠라 · 옆 장을 못 바꾸면 알림 · 인식 범위 넓힘 + 기록 · 휠라 맨 위까지) · 통 순서 바꾸기)
  load File.join(File.dirname(__FILE__), 'plan.rb')    # 도안 탭 (하부장·아일랜드를 위에서 본 모양으로 구역을 나눠 짠다 — 만드는 중)
  load File.join(File.dirname(__FILE__), 'lstep.rb')   # 하부장 단계 화면 (자리·코너 → 상판 → 양쪽 마감 → 걸레받이 → 손잡이 → 자리 잡기 → 문 자동) 2026-12-31w
  begin
    load File.join(File.dirname(__FILE__), 'tstep.rb') if File.exist?(File.join(File.dirname(__FILE__), 'tstep.rb'))   # 주방 키큰장 단계 화면 (종류 → 안쪽 구성 → 문 짝수 → 몰딩 → 옆 마감) 2026-12-31e
  rescue StandardError, SyntaxError => e
    DabinFurniture.log("키큰장 단계 화면 읽기 오류: #{e.class}: #{e.message}")
  end
  begin
    load File.join(File.dirname(__FILE__), 'istep.rb') if File.exist?(File.join(File.dirname(__FILE__), 'istep.rb'))   # 아일랜드 단계 화면 (방향 · 거실 쪽 쓰임 → 상판 → 양쪽 마감 → 걸레받이 → 손잡이 → 통 선택) 2026-12-31o
  rescue StandardError, SyntaxError => e
    DabinFurniture.log("아일랜드 단계 화면 읽기 오류: #{e.class}: #{e.message}")
  end
  load File.join(File.dirname(__FILE__), 'door.rb')    # 창고장 도어(드레스룸 도어 겸용) · 페이크 도어 탭 (통 없이 문틀 + 문짝 / 안 열리는 고정 문짝)

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('가구')
    cmd = UI::Command.new('가구 넣기') do
      DabinFurniture::Closet.reset! if defined?(DabinFurniture::Closet) && DabinFurniture::Closet.respond_to?(:reset!)      # 가구 버튼을 다시 누르면 붙박이장은 빈 화면에서 시작
      Sketchup.active_model.select_tool(DabinFurniture::BoxTool.new)
    end
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '가구 넣기 (상부장 · 하부장 · 주방 키큰장)'
    cmd.status_bar_text = '설정창이 바로 뜹니다. 탭(상부장 · 하부장 · 주방 키큰장)을 고르고 네모 박스의 앞면을 클릭하면 그 박스가 가구로 바뀝니다.'
    menu.add_item(cmd)
    menu.add_item('상부장: 벽에 두 점 찍어 넣기') { DabinFurniture.start }
    tb = UI::Toolbar.new('가구')
    tb.add_item(cmd)
    # 가구 안쪽 보기: 붙박이장·신발장의 문을 숨겼다가 다시 보이게 한다 (설정창을 열지 않아도 된다)
    cmd2 = UI::Command.new('가구 안쪽 보기') { DabinFurniture::Closet.toggle_doors if defined?(DabinFurniture::Closet) }
    icon2 = File.join(File.dirname(__FILE__), 'icon_open.png')
    if File.exist?(icon2)
      cmd2.small_icon = icon2
      cmd2.large_icon = icon2
    end
    cmd2.tooltip = '가구 안쪽 보기 (문 숨기기 / 다시 보이기)'
    cmd2.status_bar_text = '붙박이장·신발장의 문을 숨겨 안쪽을 정면에서 봅니다. 한 번 더 누르면 문이 다시 보이고 화면도 돌아옵니다.'
    menu.add_item(cmd2)
    tb.add_item(cmd2)
    # 문 열기: 이 버튼을 켠 채 가구의 문을 누르면 경첩이 움직이며 열리고, 다시 누르면 닫힌다 (가구를 고르지 않아도 된다)
    cmd3 = UI::Command.new('문 열기') do
      Sketchup.active_model.select_tool(DabinFurniture::Upper::Swing::Tool.new) if defined?(DabinFurniture::Upper::Swing::Tool)
    end
    icon3 = File.join(File.dirname(__FILE__), 'icon_swing.png')
    if File.exist?(icon3)
      cmd3.small_icon = icon3
      cmd3.large_icon = icon3
    end
    cmd3.tooltip = '문 열기 (문을 누르면 열리고 다시 누르면 닫힘)'
    cmd3.status_bar_text = '이 버튼을 켠 채 가구의 문을 누르면 열리고, 다시 누르면 닫힙니다. 스페이스를 누르면 선택 화살표로 돌아갑니다.'
    cmd3.set_validation_proc { defined?(DabinFurniture::Upper::Swing) && DabinFurniture::Upper::Swing.tool_on? ? MF_CHECKED : MF_UNCHECKED }
    menu.add_item(cmd3)
    tb.add_item(cmd3)
    tb.restore
  end
end

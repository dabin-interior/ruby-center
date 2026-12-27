# encoding: UTF-8
# 다빈 사람: 남자·여자·아이를 키를 정해 바닥에 배치하면, 팔다리를 움직이며 걸어 다닌다.
#   벽·가구를 만나면 방향을 바꾸고, 다빈 문 넣기로 넣은 여닫이문은 스스로 열고 지나간 뒤 닫는다.
#   걷기 켜기/끄기, 사람 보이기/숨기기(태그 '사람') 버튼이 있다. 움직임은 되돌리기 기록에 남지 않는다.
require 'sketchup.rb'
load File.join(File.dirname(__FILE__), 'body.rb')

module DabinPeople
  DICT = 'DabinPeople' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)
  TAG = '사람' unless defined?(TAG)

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  def self.kind
    v = Sketchup.read_default(DICT, 'kind', 'man').to_s
    Body::KINDS.key?(v) ? v : 'man'
  end

  def self.height(k)
    v = Sketchup.read_default(DICT, "height_#{k}", Body.kind(k)[:height]).to_f
    v < 400.0 ? 400.0 : (v > 2300.0 ? 2300.0 : v)
  end

  def self.label
    "#{Body.kind(kind)[:name]} 키 #{height(kind).round}"
  end

  # 종류와 키 묻기. 취소하면 false
  def self.ask
    names = Body::KINDS.map { |_, v| v[:name] }
    r = UI.inputbox(['종류', '남자 키 (mm)', '여자 키 (mm)', '아이 키 (mm)'],
                    [Body.kind(kind)[:name], height('man').round.to_s, height('woman').round.to_s, height('child').round.to_s],
                    [names.join('|'), '', '', ''], '사람 넣기')
    return false unless r
    k = Body::KINDS.find { |_, v| v[:name] == r[0].to_s }
    Sketchup.write_default(DICT, 'kind', k[0]) if k
    %w[man woman child].each_with_index do |kk, i|
      v = r[i + 1].to_s.gsub(/[^0-9.]/, '').to_f
      Sketchup.write_default(DICT, "height_#{kk}", v) if v >= 400.0 && v <= 2300.0
    end
    true
  end

  # ---------------------------------------------------------------
  # 만들기
  # ---------------------------------------------------------------
  module Builder
    def self.mat(model, name, rgb)
      m = model.materials[name]
      unless m
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(*rgb)
      end
      m
    end

    # 단면들을 이어 붙인 덩어리 하나 (양 끝은 막는다)
    def self.loft(ents, rings, material)
      mesh = Geom::PolygonMesh.new
      pr = rings.map { |rg| rg.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM) } }
      n = pr[0].size
      pr.each_cons(2) do |a, b|
        n.times do |i|
          j = (i + 1) % n
          mesh.add_polygon(a[i], a[j], b[j])
          mesh.add_polygon(a[i], b[j], b[i])
        end
      end
      [pr.first, pr.last].each do |rg|
        c = Geom::Point3d.new(rg.map { |q| q.x.to_f }.sum / n, rg.map { |q| q.y.to_f }.sum / n, rg.map { |q| q.z.to_f }.sum / n)
        n.times { |i| mesh.add_polygon(c, rg[i], rg[(i + 1) % n]) }
      end
      ents.add_faces_from_mesh(mesh, 0, material, material)
    end

    # 사람 한 명의 컴포넌트를 새로 만든다 (사람마다 옷 색과 자세가 달라서 각자 따로 만든다)
    def self.definition(model, kind)
      pal = Body.palettes.sample
      stamp = "#{Time.now.strftime('%H%M%S')}#{rand(900) + 100}"
      d = model.definitions.add("다빈 사람 #{Body.kind(kind)[:name]} #{stamp}")
      mats = {}
      pal.each { |key, rgb| mats[key] = mat(model, "다빈_사람_#{key}_#{rgb.join('_')}", rgb) }
      Body.parts(kind).each do |part|
        pd = model.definitions.add("다빈 사람 부분 #{part[:key]} #{stamp}")
        part[:lofts].each { |lf| loft(pd.entities, lf[:rings], mats[lf[:color]]) }
        # 둥글게 이어지는 선은 모두 숨긴다
        pd.entities.grep(Sketchup::Edge).each do |e|
          fs = e.faces
          next unless fs.size == 2 && (fs[0].normal % fs[1].normal) > 0.15
          e.soft = true
          e.smooth = true
        end
        i = d.entities.add_instance(pd, Geom::Transformation.new)
        i.set_attribute(DICT, 'part', part[:key].to_s)
      end
      d
    end

    # 서 있는 자리·방향·키에 맞는 변환 (사람 모양은 +Y를 보고 있으므로 가는 방향에 맞춰 돌린다)
    def self.root_tr(pos, heading, scale, bob = 0.0)
      Geom::Transformation.translation(Geom::Vector3d.new(pos.x, pos.y, pos.z.to_f + bob * scale * MM)) *
        Geom::Transformation.rotation(ORIGIN, Z_AXIS, heading - Math::PI / 2) *
        Geom::Transformation.scaling(scale)
    end

    def self.place(model, pt, kind, height)
      d = definition(model, kind)
      scale = height / Body.base_height(kind)
      heading = rand * 2 * Math::PI
      inst = model.entities.add_instance(d, root_tr(pt, heading, scale))
      inst.set_attribute(DICT, 'person', kind)
      inst.set_attribute(DICT, 'scale', scale)
      inst.name = "#{Body.kind(kind)[:name]} #{height.round}"
      inst.layer = model.layers[TAG] || model.layers.add(TAG)
      inst
    end
  end

  # ---------------------------------------------------------------
  # 걷기
  # ---------------------------------------------------------------
  module Walk
    SPEED = 850.0          # 어른이 1초에 가는 거리(mm). 키에 비례해 달라진다
    STRIDE = 1350.0        # 두 걸음에 가는 거리(mm)
    TURN = 200.0 * Math::PI / 180   # 1초에 도는 각도

    def self.on?
      @on ? true : false
    end

    def self.start
      @on = true
      @last = Time.now.to_f
      @timer ||= UI.start_timer(0.04, true) { tick }
    end

    def self.stop
      @on = false      # 타이머는 잠깐 더 돌며 자세를 바로 세운 뒤 스스로 멈춘다
    end

    def self.toggle
      on? ? stop : start
      on?
    end

    def self.states
      @states ||= {}
    end

    # 모델 맨 바깥에 있는 사람들 (1초에 한 번 다시 센다)
    def self.people(model)
      now = Time.now.to_f
      if @list.nil? || now - (@list_at || 0) > 1.0 || @list.any? { |i| !i.valid? }
        @list = model.entities.grep(Sketchup::ComponentInstance).select { |i| i.get_attribute(DICT, 'person') }
        @list_at = now
      end
      @list
    end

    def self.forget
      @list = nil
    end

    def self.state_of(inst)
      st = states[inst]
      return st if st
      tr = inst.transformation
      kind = inst.get_attribute(DICT, 'person').to_s
      scale = inst.get_attribute(DICT, 'scale', 1.0).to_f
      heading = Math.atan2(tr.yaxis.y, tr.yaxis.x)      # 사람의 앞(+Y)이 가리키는 방향
      parts = {}
      inst.definition.entities.grep(Sketchup::ComponentInstance).each do |p|
        key = p.get_attribute(DICT, 'part')
        parts[key.to_sym] = p if key
      end
      states[inst] = { kind: kind, scale: scale, pos: tr.origin, heading: heading, target: heading, phase: rand * 6.28,
                       amount: 0.0, wander: Time.now.to_f + 2.0 + rand * 4.0, skip: {}, parts: parts }
    end

    # 쏘아 보기: 도면 그림, 자기 자신, 지금 지나가려는 문은 건너뛴다. [거리(mm), 경로] 또는 nil
    def self.look(model, inst, st, org, dir)
      o = org
      6.times do
        r = model.raytest([o, dir])
        return nil unless r
        path = r[1] || []
        skip = path.include?(inst) || path.any? { |e| e.is_a?(Sketchup::Image) || st[:skip][e] }
        return [org.distance(r[0]).to_f / MM, path] unless skip
        o = r[0].offset(dir, 1.0 * MM)
      end
      nil
    end

    def self.dirv(a)
      Geom::Vector3d.new(Math.cos(a), Math.sin(a), 0)
    end

    def self.wrap(a)
      a -= 2 * Math::PI while a > Math::PI
      a += 2 * Math::PI while a < -Math::PI
      a
    end

    # 막히지 않은 새 방향을 고른다
    def self.pick_way(model, inst, st, eye)
      best = nil
      10.times do
        a = st[:heading] + (rand * 2 - 1) * Math::PI
        h = look(model, inst, st, eye, dirv(a))
        d = h ? h[0] : 9000.0
        best = [d, a] if best.nil? || d > best[0]
        break if d > 2500.0
      end
      best[1]
    end

    def self.step(model, inst, st, dt, now)
      sc = st[:scale]
      walking = on?
      eye = Geom::Point3d.new(st[:pos].x, st[:pos].y, st[:pos].z.to_f + 1000.0 * sc * MM)
      if walking
        st[:skip].delete_if { |_, till| till < now }
        fwd = look(model, inst, st, eye, dirv(st[:heading]))
        d = fwd ? fwd[0] : 9000.0
        # 문 앞이면 문을 연다
        if fwd && d < 1000.0
          door = Doors.find(fwd[1])
          if door && Doors.open(model, door, st[:pos])
            st[:skip][door] = now + 8.0      # 문이 열리는 동안과 지나가는 동안은 그 문을 장애물로 보지 않는다
            d = 9000.0
          end
        end
        low = look(model, inst, st, Geom::Point3d.new(st[:pos].x, st[:pos].y, st[:pos].z.to_f + 250.0 * sc * MM), dirv(st[:heading]))
        d = low[0] if low && low[0] < d && !(low[1] && Doors.find(low[1]) && st[:skip].any?)
        if d < 520.0
          st[:target] = pick_way(model, inst, st, eye) if wrap(st[:target] - st[:heading]).abs < 0.2
        else
          # 어깨가 스칠 것 같으면 반대쪽으로 조금 튼다
          l = look(model, inst, st, eye, dirv(st[:heading] + 0.5))
          r = look(model, inst, st, eye, dirv(st[:heading] - 0.5))
          st[:target] = st[:heading] - 0.45 if l && l[0] < 420.0 && !(r && r[0] < 420.0)
          st[:target] = st[:heading] + 0.45 if r && r[0] < 420.0 && !(l && l[0] < 420.0)
          if now > st[:wander]
            st[:wander] = now + 3.0 + rand * 6.0
            a = st[:heading] + (rand * 2 - 1) * 1.1
            h = look(model, inst, st, eye, dirv(a))
            st[:target] = a if h.nil? || h[0] > 1500.0
          end
        end
      end
      diff = wrap(st[:target] - st[:heading])
      turn = [[diff, TURN * dt].min, -TURN * dt].max
      st[:heading] = wrap(st[:heading] + turn) if walking
      go = walking ? [1.0 - diff.abs / 0.9, 0.0].max : 0.0
      go = 0.0 if walking && d < 300.0
      st[:amount] += ((walking ? [go, 0.25].max : 0.0) - st[:amount]) * [dt * 6.0, 1.0].min
      v = SPEED * sc * go
      st[:pos] = st[:pos].offset(dirv(st[:heading]), v * dt * MM) if v > 0
      st[:phase] += 2 * Math::PI * (SPEED * sc * [go, 0.25].max) / (STRIDE * sc) * dt if walking
      pose, bob = Body.pose(st[:phase], st[:amount], st[:kind])
      inst.move!(Builder.root_tr(st[:pos], st[:heading], sc, bob))
      st[:parts].each do |key, p|
        next unless p.valid?
        tr = Geom::Transformation.new
        (pose[key] || []).each do |piv, a|
          tr *= Geom::Transformation.rotation(Geom::Point3d.new(piv[0] * MM, piv[1] * MM, piv[2] * MM), X_AXIS, a)
        end
        p.move!(tr)
      end
      st[:amount]
    end

    def self.tick
      model = Sketchup.active_model
      now = Time.now.to_f
      dt = [[now - (@last || now), 0.1].min, 0.0].max
      @last = now
      moving = 0.0
      people(model).each do |inst|
        next unless inst.valid?
        st = state_of(inst)
        moving += step(model, inst, st, dt, now)
      end
      Doors.tick(model, now, people(model).map { |i| states[i] && states[i][:pos] }.compact)
      model.active_view.invalidate
      # 걷기를 껐고 모두 바로 섰으면 타이머를 멈춘다
      if !on? && moving < 0.02 && !Doors.busy?
        UI.stop_timer(@timer) if @timer
        @timer = nil
        states.clear
      end
    rescue StandardError => e
      DabinPeople.log("걷기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      UI.stop_timer(@timer) if @timer
      @timer = nil
      @on = false
    end
  end

  # ---------------------------------------------------------------
  # 문: 다빈 문 넣기로 넣은 여닫이문을 사람이 다가가면 열고, 지나가면 닫는다
  # ---------------------------------------------------------------
  module Doors
    DD = 'DabinDoorFit' unless defined?(DD)
    STEPS = [0.0, 0.3, 0.6, 0.85, 1.0].freeze

    def self.jobs
      @jobs ||= {}
    end

    def self.busy?
      !jobs.empty?
    end

    def self.usable?
      defined?(DabinDoorFit::Swing) && DabinDoorFit::Swing.respond_to?(:set_angle)
    end

    # 쏘아 본 경로 안에 여닫이문이 있으면 그 문
    def self.find(path)
      return nil unless usable?
      door = (path || []).find do |e|
        (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.get_attribute(DD, 'door')
      end
      return nil unless door
      return nil if door.get_attribute(DD, 'no_swing') || door.get_attribute(DD, 'kind') == 'slide'
      return nil unless door.get_attribute(DD, 'axis_pt') && door.get_attribute(DD, 'axis_vec')
      door
    end

    def self.angle
      a = Sketchup.read_default(DD, 'open_angle', 80.0).to_f
      a > 10.0 && a <= 180.0 ? a : 80.0
    end

    # 문 열기 시작. 이미 열려 있거나 열리는 중이면 그대로 두고 true
    def self.open(_model, door, at)
      j = jobs[door]
      if j
        j[:last_near] = Time.now.to_f
        return true
      end
      cur = door.get_attribute(DD, 'angle', 0.0).to_f
      return true if cur.abs > 5.0       # 사람이 열어 둔 문: 그대로 지나간다
      jobs[door] = { at: Geom::Point3d.new(at.x, at.y, at.z), dir: 1, i: 0, next: 0.0, target: angle, last_near: Time.now.to_f }
      true
    rescue StandardError
      false
    end

    def self.tick(model, now, positions)
      jobs.delete_if { |door, _| !door.valid? }
      jobs.each do |door, j|
        near = positions.any? { |p| p.distance(j[:at]).to_f / MM < 1500.0 }
        j[:last_near] = now if near
        # 다 열린 뒤 2초 넘게 아무도 근처에 없으면 닫는다
        if j[:dir] == 1 && j[:i] == STEPS.size - 1 && now - j[:last_near] > 2.0
          j[:dir] = -1
          j[:next] = now
        end
        next if now < j[:next]
        if j[:dir] == 1 && j[:i] < STEPS.size - 1
          j[:i] += 1
        elsif j[:dir] == -1 && j[:i] > 0
          j[:i] -= 1
        else
          next
        end
        j[:next] = now + 0.09
        DabinDoorFit::Swing.set_angle(model, door, j[:target] * STEPS[j[:i]])
      end
      jobs.delete_if { |_, j| j[:dir] == -1 && j[:i].zero? }
    rescue StandardError => e
      DabinPeople.log("문 오류: #{e.class}: #{e.message}")
      jobs.clear
    end
  end

  # ---------------------------------------------------------------
  # 넣는 도구
  # ---------------------------------------------------------------
  class PlaceTool
    # 실행 중 마우스: 기본 화살표 + 오른쪽 아래 이 루비 아이콘
    def cursor_file; 'cursor.png'; end
    def onSetCursor
      h = self.class.instance_variable_get(:@dabin_cur) || self.class.instance_variable_set(:@dabin_cur, {})
      f = cursor_file
      unless h.key?(f)
        ic = File.join(File.dirname(__FILE__), f)
        h[f] = File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : false
      end
      UI.set_cursor(h[f]) if h[f]
    end
    def activate
      @pt = nil
      show_help
    end

    def deactivate(view)
      view.invalidate
    end

    def resume(view)
      show_help
      view.invalidate
    end

    def show_help
      Sketchup.status_text = "사람 넣기 (#{DabinPeople.label}): 바닥을 클릭하면 그 자리에 섭니다. 계속 클릭하면 계속 넣습니다."
    end

    # 마우스 아래의 바닥 (위를 보는 가로 면)
    def floor_at(view, x, y)
      r = view.model.raytest(view.pickray(x, y))
      return nil unless r
      face = (r[1] || []).last
      return nil unless face.is_a?(Sketchup::Face)
      tr = Geom::Transformation.new
      r[1][0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
      n = face.normal.transform(tr)
      return nil if n.length < 1.0e-9 || (n.z / n.length).abs < 0.9
      r[0]
    rescue StandardError
      nil
    end

    def onMouseMove(_flags, x, y, view)
      @pt = floor_at(view, x, y)
      view.tooltip = @pt ? DabinPeople.label : ''
      view.invalidate
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @pt
        bb.add(@pt.offset(Z_AXIS, 2300.0 * MM))
        bb.add(@pt.offset(X_AXIS, 400.0 * MM))
        bb.add(@pt.offset(X_AXIS, -400.0 * MM))
      end
      bb
    end

    def draw(view)
      return unless @pt
      h = DabinPeople.height(DabinPeople.kind) * MM
      ring = (0...24).map { |i| a = 2 * Math::PI * i / 24; Geom::Point3d.new(@pt.x + 220.0 * MM * Math.cos(a), @pt.y + 220.0 * MM * Math.sin(a), @pt.z) }
      view.drawing_color = Sketchup::Color.new(40, 110, 230, 80)
      view.draw(GL_POLYGON, ring)
      view.line_width = 2
      view.drawing_color = Sketchup::Color.new(30, 90, 200)
      view.draw(GL_LINE_LOOP, ring)
      view.draw(GL_LINES, [@pt, @pt.offset(Z_AXIS, h)])
      sc = view.screen_coords(@pt.offset(Z_AXIS, h))
      view.draw_text(Geom::Point3d.new(sc.x + 10, sc.y, 0), DabinPeople.label)
    end

    def onLButtonDown(_flags, x, y, view)
      pt = floor_at(view, x, y)
      unless pt
        UI.beep
        Sketchup.status_text = '바닥(위를 보는 면)을 클릭하세요.'
        return
      end
      model = view.model
      model.start_operation('사람 넣기', true)
      begin
        k = DabinPeople.kind
        Builder.place(model, pt, k, DabinPeople.height(k))
        model.commit_operation
        Walk.forget
        Walk.start
        DabinPeople.log("넣기: #{DabinPeople.label}")
      rescue StandardError => e
        model.abort_operation
        DabinPeople.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.messagebox("사람을 넣지 못했습니다.\n#{e.message}")
      end
      view.invalidate
    end
  end

  def self.start_place
    return unless ask
    Sketchup.active_model.select_tool(PlaceTool.new)
  end

  # 사람 보이기/숨기기 (태그 '사람')
  def self.toggle_show
    model = Sketchup.active_model
    layer = model.layers[TAG]
    unless layer
      UI.beep
      Sketchup.status_text = '아직 넣은 사람이 없습니다.'
      return
    end
    model.start_operation("사람 #{layer.visible? ? '숨기기' : '보이기'}", true)
    layer.visible = !layer.visible?
    model.commit_operation
  rescue StandardError => e
    log("보이기/숨기기 오류: #{e.class}: #{e.message}")
  end

  def self.shown?
    l = Sketchup.active_model.layers[TAG]
    l && l.visible?
  end

  # 넣어 둔 사람을 한 번에 모두 지운다 (묻지 않고 바로. 잘못 눌렀으면 Ctrl+Z로 되돌린다)
  def self.remove_all
    model = Sketchup.active_model
    ps = model.entities.grep(Sketchup::ComponentInstance).select { |i| i.get_attribute(DICT, 'person') }
    if ps.empty?
      UI.beep
      Sketchup.status_text = '지울 사람이 없습니다.'
      return
    end
    Walk.stop
    Walk.states.clear
    model.start_operation('사람 모두 지우기', true)
    model.entities.erase_entities(ps)
    # 남은 사람 부품(컴포넌트 목록에 쌓이는 것)도 치운다. 다른 컴포넌트는 건드리지 않는다
    model.definitions.to_a.each do |d|
      next unless d.valid? && d.name.to_s.start_with?('다빈 사람') && d.instances.empty?
      begin
        model.definitions.remove(d)
      rescue StandardError
        nil
      end
    end
    # 사람 옷·피부 색(재질)과 사람 태그도 더 쓰는 곳이 없으니 치운다
    model.materials.to_a.each do |m|
      next unless m.valid? && m.name.to_s.start_with?('다빈_사람_')
      begin
        model.materials.remove(m)
      rescue StandardError
        nil
      end
    end
    lay = model.layers[TAG]
    begin
      model.layers.remove(lay) if lay && model.active_layer != lay
    rescue StandardError
      nil
    end
    model.commit_operation
    Walk.forget
    Sketchup.status_text = "사람 #{ps.size}명을 지웠습니다. (Ctrl+Z로 되돌릴 수 있습니다)"
  rescue StandardError => e
    model.abort_operation
    log("모두 지우기 오류: #{e.class}: #{e.message}")
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('사람')
    tb = UI::Toolbar.new('사람')
    add = lambda do |title, icon_name, tip, check, &blk|
      cmd = UI::Command.new(title, &blk)
      icon = File.join(File.dirname(__FILE__), icon_name)
      if File.exist?(icon)
        cmd.small_icon = icon
        cmd.large_icon = icon
      end
      cmd.tooltip = title
      cmd.status_bar_text = tip
      if check
        # 눈 버튼은 켜져 있으면 뜬 눈, 꺼져 있으면 감은 눈으로 아이콘을 바꾼다
        off_icon = icon.sub('.png', '_off.png')
        eye_state = nil
        cmd.set_validation_proc do
          on = check.call ? true : false
          if on != eye_state && File.exist?(off_icon)
            eye_state = on
            cmd.small_icon = on ? icon : off_icon
            cmd.large_icon = on ? icon : off_icon
          end
          on ? MF_CHECKED : MF_UNCHECKED
        end
      end
      menu.add_item(cmd)
      tb.add_item(cmd)
    end
    add.call('사람 넣기', 'icon_add.png', '남자·여자·아이와 키를 고른 뒤 바닥을 클릭하면 사람이 섭니다.', nil) { DabinPeople.start_place }
    add.call('걷기 켜기/끄기', 'icon_walk.png', '넣어 둔 사람들이 걸어 다니게 하거나 멈춥니다.', -> { DabinPeople::Walk.on? }) { DabinPeople::Walk.toggle }
    add.call('사람 보이기/숨기기', 'icon_eye.png', "사람 태그를 켜거나 끕니다.", -> { l = Sketchup.active_model.layers[DabinPeople::TAG]; l.nil? || l.visible? }) { DabinPeople.toggle_show }
    add.call('사람 모두 지우기', 'icon_clear.png', '넣어 둔 사람을 한 번에 모두 지웁니다. (Ctrl+Z로 되돌릴 수 있습니다)', nil) { DabinPeople.remove_all }
    # 도구모음은 "지난번 상태 되살리기"만 한다 (자리가 잘 유지되는 다빈 벽라인과 같은 방식).
    # show 로 띄우면 스케치업 2025에서는 붙여 둔 자리를 무시하고 화면 가운데에 떠 버린다
    begin
      File.open(File.join(File.dirname(File.dirname(__FILE__)), 'dabin_toolbar_log.txt'), 'a:UTF-8') do |f|
        f.puts("#{Time.now} #{File.basename(File.dirname(__FILE__))} 지난 상태 #{tb.get_last_state}")
      end
    rescue StandardError
      nil
    end
    tb.restore
  end
end

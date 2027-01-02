# encoding: UTF-8
# 다빈 가전 - 품번을 고르면 그 치수와 문 구성대로 가전을 넣는다 (냉장고 = 이 파일 + parts.rb, 인덕션 = cooktop.rb, 시스템에어컨 = aircon.rb, 로봇청소기 = robot.rb), 벽걸이 TV = tv.rb)
require 'sketchup.rb'
require 'json'
load File.join(File.dirname(__FILE__), 'parts.rb')
load File.join(File.dirname(__FILE__), 'cooktop.rb')
load File.join(File.dirname(__FILE__), 'aircon.rb')
load File.join(File.dirname(__FILE__), 'robot.rb')
load File.join(File.dirname(__FILE__), 'tv.rb')
load File.join(File.dirname(__FILE__), 'dish.rb')

module DabinAppliance
  MM = 1.0 / 25.4 unless defined?(MM)
  DICT = 'DabinAppliance' unless defined?(DICT)

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.exist?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now.strftime('%m-%d %H:%M:%S')} #{msg}") }
  rescue StandardError
    nil
  end

  # 지금 고른 것: { fam:, code:, w:, h:, d:, hinge:, type: }
  def self.pick
    fam = Data.find(Sketchup.read_default(DICT, 'fam', 'rf60')) || Data::FRIDGES[0]
    num = lambda { |k, dv| v = Sketchup.read_default(DICT, k, dv).to_f; v > 50 ? v : dv }
    { fam: fam, code: Sketchup.read_default(DICT, 'code', '').to_s, type: fam[:type],
      w: num.call('w', fam[:w]), h: num.call('h', fam[:h]), d: num.call('d', fam[:d]),
      hinge: Sketchup.read_default(DICT, 'hinge', 'L').to_s == 'R' ? 'R' : 'L',
      color: color_key('color'), color2: color_key('color2') }
  end

  # ---- 설치 틈 규칙 (삼성·LG 설치 가이드 기준, mm) ----
  # 제품 사이. 삼성: 기본 10, 변온 1도어(RZ24)가 끼면 문 열림 방향이 다르면 7·같으면 15
  #            LG (설치가이드): Fit & Max 끼리 8, 그 밖(빌트인 타입·구형 컨버터블)은 11.
  #            다만 구형 컨버터블의 손잡이가 옆 제품의 경첩 쪽과 마주 보면 12 를 더해 23
  #            (손잡이끼리 마주 보면 문이 서로 반대로 열려서 간섭이 없으므로 11)
  OLD_CONV = %w[lg_x322 lg_y322 lg_z322].freeze unless defined?(OLD_CONV)
  def self.gap_between(a, b)
    fa = a[:fam]; fb = b[:fam]
    return 50.0 if fa[:fs] || fb[:fs]               # 프리스탠딩은 페어 설치 불가: 옆 50 을 그대로 띄운다
    if fa[:brand] == 'LG' || fb[:brand] == 'LG'
      return 8.0 if fa[:brand] == fb[:brand] && fa[:fm] && fb[:fm]
      ha = OLD_CONV.include?(fa[:id]) && a[:hinge] == 'L'   # 왼쪽 제품의 손잡이가 오른쪽(사이)에 있다
      hb = OLD_CONV.include?(fb[:id]) && b[:hinge] == 'R'   # 오른쪽 제품의 손잡이가 왼쪽(사이)에 있다
      return ha ^ hb ? 23.0 : 11.0
    end
    if (fa[:id] == 'rz24' || fb[:id] == 'rz24') && a[:type] == '1d' && b[:type] == '1d'
      a[:hinge] == b[:hinge] ? 15.0 : 7.0
    else
      10.0
    end
  end

  # 냉장고장 옆판(EP)과 끝 제품 사이. 제품마다 정해진 값(eg). 다만 삼성은 4도어·김치 3·4도어(Max 제외)가 낀 조합이면 양 끝 모두 12
  def self.end_gap(us, u)
    if u[:fam][:brand] == '삼성' && !u[:fam][:fs] && us.any? { |x| x[:fam][:brand] == '삼성' && x[:fam][:eg] == 12.0 }
      return 12.0
    end
    u[:fam][:eg]
  end

  # 넣을 가전들 (왼쪽부터). 조합을 만들어 두었으면 그 조합, 아니면 지금 고른 한 대
  def self.units
    raw = Sketchup.read_default(DICT, 'combo', '').to_s
    list = begin
      raw.empty? ? [] : JSON.parse(raw.gsub("'", '"'))
    rescue StandardError
      []
    end
    out = list.map do |u|
      fam = Data.find(u['fam'])
      next nil unless fam
      num = lambda { |k| v = u[k].to_f; v > 50 ? v : fam[k.to_sym] }
      { fam: fam, code: u['code'].to_s, type: fam[:type], w: num.call('w'), h: num.call('h'), d: num.call('d'),
        hinge: u['hinge'].to_s == 'R' ? 'R' : 'L',
        color: Parts::COLORS.key?(u['c1'].to_s) ? u['c1'].to_s : (fam[:brand] == 'LG' ? 'lwhite' : 'white'),
        color2: Parts::COLORS.key?(u['c2'].to_s) ? u['c2'].to_s : (fam[:brand] == 'LG' ? 'lwhite' : 'white') }
    end.compact
    out.empty? ? [pick] : out
  end

  FS_BACK = 50.0 unless defined?(FS_BACK)       # 장보다 깊은 프리스탠딩 제품의 뒤 여유
  BACK_ROOM = 30.0 unless defined?(BACK_ROOM)   # 냉장고 뒤에 더 두는 여유 (냉장고장 깊이·EP 를 그만큼 키운다)

  # 조합의 자리 잡기. { xs: 각 가전의 왼쪽 x, gaps: 제품 사이 틈들, lg·rg: 왼쪽·오른쪽 옆판과의 틈,
  #                     gw·gh·gd: 냉장고장 안쪽 가로·높이·깊이, sum: 제품 가로 합 }
  def self.layout(us)
    # 양 끝 옆판과의 틈은 좌우 같게: 두 끝 제품에 필요한 값 중 큰 쪽 (가이드의 조합 예시도 좌우가 같다)
    lg = rg = [end_gap(us, us[0]), end_gap(us, us[-1])].max
    # 프리스탠딩이 섞이면 세트 설치가 아니므로 끝 제품마다 자기 값
    if us.any? { |u| u[:fam][:fs] }
      lg = end_gap(us, us[0]); rg = end_gap(us, us[-1])
    end
    xs = []; gaps = []; x = lg
    us.each_with_index do |u, i|
      xs << x
      x += u[:w]
      next unless us[i + 1]
      g = gap_between(u, us[i + 1])
      gaps << g
      x += g
    end
    hmax = us.map { |u| u[:h] }.max; dmax = us.map { |u| u[:d] }.max
    # 프리스탠딩은 장 깊이를 정하는 데서 뺀다 (장보다 깊어서 앞으로 나오는 제품)
    dfit = us.reject { |u| u[:fam][:fs] }.map { |u| u[:d] }.max || 0.0
    gd0 = [us.map { |u| u[:fam][:od] }.max, dfit + 2.0].max + BACK_ROOM
    # 프리스탠딩 장 스타일 'flush': 장을 깊게 해서 냉장고 문 앞과 장 앞선을 맞춘다 (깊이 = 제품 깊이 + 뒤 50, 제조사 설치공간 깊이와 같은 값)
    fsd = us.select { |u| u[:fam][:fs] }.map { |u| u[:d] + FS_BACK }.max
    gd0 = [gd0, fsd].max if fsd && cab[:fs] == 'flush'
    gh0 = [us.map { |u| u[:fam][:oh] }.max, hmax + 5.0].max
    # ys = 제품을 앞으로 당기는 양: 문 앞이 냉장고장 앞 라인(깊이 gd)에 딱 맞게. 남는 틈은 뒤로 간다
    #      장보다 깊은 프리스탠딩은 뒤를 50 띄우고 앞으로 나온다
    { xs: xs, ys: us.map { |u| gd0 - u[:d] >= BACK_ROOM ? -(gd0 - u[:d]) : -FS_BACK }, dmax: dmax, hmax: hmax, gaps: gaps, lg: lg, rg: rg, gw: x + rg, gh: gh0, gd: gd0, sum: us.inject(0.0) { |a, u| a + u[:w] } }
  end

  # 냉장고장 옵션. { on:, h: 최종 높이, mould: none/in/out, gap: 냉장고와 위 장 문 사이 틈 }
  def self.cab
    h = Sketchup.read_default(DICT, 'cab_h', 2300).to_f
    g = Sketchup.read_default(DICT, 'cab_gap', 20).to_f
    m = Sketchup.read_default(DICT, 'cab_mould', 'none').to_s
    { on: Sketchup.read_default(DICT, 'cab', false).to_s == 'true', h: h > 1000 ? h : 2300.0,
      mould: %w[none in out].include?(m) ? m : 'none', gap: g >= 0 && g <= 200 ? g : 20.0,
      fs: Sketchup.read_default(DICT, 'cab_fs', 'out').to_s == 'flush' ? 'flush' : 'out' }
  end

  def self.color_key(k)
    v = Sketchup.read_default(DICT, k, 'white').to_s
    Parts::COLORS.key?(v) ? v : 'white'
  end

  def self.rot
    v = Sketchup.read_default(DICT, 'rot', 0).to_i
    [0, 90, 180, 270].include?(v) ? v : 0
  end

  def self.label(pk = pick)
    nm = pk[:code].empty? ? pk[:fam][:name] : pk[:code]
    "#{pk[:fam][:brand]} #{nm} #{pk[:w].round}×#{pk[:h].round}×#{pk[:d].round}"
  end

  module Builder
    COLORS = { seam: ['다빈_가전_패널 틈', [52, 54, 58]], frame: ['다빈_가전_문틀 메탈 Metal', [200, 202, 205]], grip: ['다빈_가전_손잡이 홈', [150, 153, 158]],
               body: ['다빈_가전_몸통', [228, 229, 230]], dark: ['다빈_가전_틈', [38, 40, 44]], slat: ['다빈_가전_통풍구', [86, 88, 92]],
               top: ['다빈_가전_윗판', [196, 198, 201]], leg: ['다빈_가전_다리', [58, 58, 60]],
               ep: ['다빈_냉장고장_EP', [238, 236, 230]], cbody: ['다빈_냉장고장_몸통', [246, 245, 241]], cdoor: ['다빈_냉장고장_문', [238, 236, 230]],
               cmould: ['다빈_냉장고장_몰딩', [232, 229, 222]] }.freeze

    # 재질. :panel / :panel2 는 고른 패널 색으로
    def self.mat(model, key, pk = nil)
      if key == :panel || key == :panel2
        cn, rgb = Parts::COLORS[pk[key == :panel ? :color : :color2]]
        name = "다빈_가전_패널 #{cn}"
      else
        name, rgb = COLORS[key]
      end
      m = model.materials[name]
      unless m
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(*rgb)
      end
      m
    end

    def self.box(ents, q, m)
      _nm, _k, x0, x1, y0, y1, z0, z1 = q
      g = ents.add_group
      pts = [[x0, y0], [x1, y0], [x1, y1], [x0, y1]].map { |x, y| Geom::Point3d.new(x * MM, y * MM, z0 * MM) }
      f = g.entities.add_face(pts)
      f.reverse! if f.normal.z < 0
      f.pushpull((z1 - z0) * MM)
      g.entities.grep(Sketchup::Face).each { |fc| fc.material = m }
      g.name = q[0]
      g
    end

    # 문 한 짝: 면 자료로 만들고, 모따기처럼 완만하게 이어지는 곳의 선은 숨긴다
    def self.mesh(ents, name, polys, model, pk)
      g = ents.add_group
      polys.each do |mk, list|
        next if list.empty?
        m = mat(model, mk, pk)
        mesh = Geom::PolygonMesh.new
        list.each { |poly| mesh.add_polygon(poly.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM) }) }
        g.entities.add_faces_from_mesh(mesh, 0, m, m)
      end
      g.entities.grep(Sketchup::Edge).each do |ed|
        fs = ed.faces
        next unless fs.size == 2 && (fs[0].normal % fs[1].normal).abs > 0.5
        ed.soft = true
        ed.smooth = true
      end
      g.name = name
      g
    end

    # 냉장고장 (EP 양쪽 + 위 장 + 몰딩) 을 한 그룹으로 만든다
    def self.cabinet(model, ents, us, lay, cab, tr)
      hh = [cab[:h], lay[:gh] + 120.0].max
      g = ents.add_group
      # 위 장 몸통(안쪽 목대)은 다른 가구의 안쪽과 같은 색(가구 루비의 한솔 페즈크림)으로 통일한다. EP·문·몰딩은 색 없이 둔다
      inner = defined?(::DabinFurniture::Closet::Build) && ::DabinFurniture::Closet::Build.respond_to?(:inner) ? ::DabinFurniture::Closet::Build.inner(model) : nil
      Parts.cabinet(us, lay[:xs], lay[:gw], lay[:gh], lay[:gd], hh, cab[:mould], lay[:hmax], cab[:gap]).each { |q| box(g.entities, q, q[1] == :cbody ? inner : nil) }      # 냉장고장은 색 없이 만든다 → 묶음에 한 번 칠하면 다 칠해진다 (마감은 현장에서 정하는 것)
      g.name = "냉장고장 안쪽 #{lay[:gw].round} × 높이 #{hh.round} × 깊이 #{lay[:gd].round}"
      # 위 장 문에 경첩을 단다 (가구 루비의 경첩 · 문 열기 도구를 그대로 쓴다 → 문 열기 버튼으로 열린다). 가구 루비가 없으면 건너뛴다
      begin
        ub = defined?(::DabinFurniture::Upper::Build) ? ::DabinFurniture::Upper::Build : nil
        ub.hinges(model, g, Parts.cabinet_hinges(us, lay[:xs], lay[:gw], lay[:gh], lay[:gd], hh, cab[:mould], lay[:hmax], cab[:gap])) if ub && ub.respond_to?(:hinges)
      rescue StandardError => e
        DabinAppliance.log("냉장고장 경첩 달기 오류: #{e.class}: #{e.message}")
      end
      g.transformation = tr
      g.set_attribute(DICT, 'item', 'fridge_cab')
      g.layer = model.layers['가구'] || model.layers.add('가구')      # 냉장고장도 가구다: 가구 루비와 같은 '가구' 태그에 넣는다
      g
    end

    # 소스(정의) 이름은 제품명 그대로 쓴다. 우리가 만든 것인지는 속성(sname)으로, 모양이 바뀌었는지는 판 번호(sver)로 알아본다.
    # 같은 이름의 옛 판이 모델에 있으면 그 자리에서 새 모양으로 바꾸고, 남이 만든 같은 이름은 건드리지 않는다.
    def self.take(model, name, ver)
      d = model.definitions.find { |x| x.valid? && x.get_attribute(DICT, 'sname') == name }
      return [d, false] if d && d.entities.size > 0 && d.get_attribute(DICT, 'sver').to_i == ver
      if d
        d.entities.clear!
      else
        d = model.definitions.add(name)
        d.set_attribute(DICT, 'sname', name)
      end
      d.set_attribute(DICT, 'sver', ver)
      [d, true]
    end

    def self.definition(model, pk)
      cn = Parts::COLORS[pk[:color]][0] + (pk[:color2] != pk[:color] && pk[:type] != '1d' ? '+' + Parts::COLORS[pk[:color2]][0] : '')
      # 이름 = 회사 + 품번(없으면 제품명) + 색. 크기를 고쳐 넣었을 때만 크기를 덧붙인다
      fm = pk[:fam]
      nm = pk[:code].empty? ? fm[:name] : pk[:code]
      sz = [pk[:w], pk[:h], pk[:d]] == [fm[:w], fm[:h], fm[:d]] ? '' : " #{pk[:w].round}×#{pk[:h].round}×#{pk[:d].round}"
      name = "#{fm[:brand]} #{nm}#{sz}" + (pk[:hinge] == 'R' ? ' (좌열림)' : '') + " #{cn}"
      d, fresh = take(model, name, 4)
      return d unless fresh
      Parts.fridge(pk[:type], pk[:w], pk[:h], pk[:d], pk[:hinge]).each { |q| box(d.entities, q, mat(model, q[1])) }
      Parts.fridge_meshes(pk[:type], pk[:w], pk[:h], pk[:d], pk[:hinge]).each { |nm, polys| mesh(d.entities, nm, polys, model, pk) }
      d.description = "#{pk[:fam][:brand]} #{pk[:fam][:name]} / 품번 #{pk[:code].empty? ? '-' : pk[:code]} / 가로 #{pk[:w].round} · 높이 #{pk[:h].round} · 깊이 #{pk[:d].round} / 원점 = 뒤 왼쪽 바닥 모서리"
      d.set_attribute(DICT, 'item', 'fridge')
      d.set_attribute(DICT, 'code', pk[:code])
      d
    end
  end

  # ---------------------------------------------------------------
  # 넣기 도구: 바닥(위를 보는 면)에 마우스를 올리면 미리보기, 클릭하면 놓인다. Tab = 90도씩 돌리기
  # 기준점 = 냉장고장 안쪽의 뒤 왼쪽 바닥 구석 (제품은 거기서 옆 틈만큼 떨어져 놓인다)
  # 조합(여러 대)이면 왼쪽부터 나란히 한 번에 넣는다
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
      @ip = Sketchup::InputPoint.new
      @hit = nil
      @us = DabinAppliance.units
      @lay = DabinAppliance.layout(@us)
      @cab = DabinAppliance.cab
      help
    end

    def title
      @us.size > 1 ? "가전 #{@us.size}대 조합 (제품 가로 합 #{@lay[:sum].round})" : DabinAppliance.label(@us[0])
    end

    def help
      Sketchup.status_text = "#{title}: 바닥에 마우스를 올리고 클릭하세요. 기준점(빨간 점)은 #{@cab && @cab[:on] ? '왼쪽 EP 바깥 뒤 모서리' : '냉장고장 안쪽 뒤 왼쪽 구석'}, 주황 선이 앞(문)입니다. Tab = 90도씩 돌리기. 이미 넣은 가전에 마우스를 올리면 그 옆에 나란히 붙습니다."
    end

    def resume(view)
      help
      view.invalidate
    end

    def deactivate(view)
      view.invalidate
    end

    def onCancel(_reason, view)
      @hit = nil
      view.invalidate
    end

    def onKeyDown(key, _repeat, _flags, view)
      return unless key == 9
      Sketchup.write_default(DICT, 'rot', (DabinAppliance.rot + 90) % 360)
      @hit = @side ? @hit : find
      view.invalidate
      true
    end

    # 마우스 아래에 이미 넣은 가전이 있으면, 그 옆(마우스가 있는 쪽)에 뒤를 맞춰 나란히 붙일 자리
    def beside(view, x, y)
      ph = view.pick_helper
      ph.do_pick(x, y)
      path = ph.path_at(0) || []
      inst = path[0]
      return nil unless inst.is_a?(Sketchup::ComponentInstance) && inst.get_attribute(DICT, 'item') == 'fridge'
      trw = view.model.edit_transform * inst.transformation
      wn = inst.get_attribute(DICT, 'w').to_f
      wn = inst.definition.bounds.width.to_f * 25.4 if wn <= 0
      loc = @ip.position.transform(trw.inverse)
      # 조합의 첫 제품 왼쪽(또는 끝 제품 오른쪽)이 이웃 제품에서 10mm 떨어지게
      ox = loc.x.to_f * 25.4 > wn / 2.0 ? wn + 10.0 - @lay[:lg] : -10.0 - @lay[:gw] + @lay[:rg]
      # 문 앞 라인을 이웃 제품에 맞춘다
      dn = inst.get_attribute(DICT, 'd').to_f
      oy = dn > 0 && @lay[:gd] - dn >= BACK_ROOM ? @lay[:gd] - dn : 0.0
      trw * Geom::Transformation.new(Geom::Point3d.new(ox * MM, oy * MM, 0))
    rescue StandardError => e
      DabinAppliance.log("옆자리 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 냉장고장을 같이 만들 때 찍은 점에서 안쪽으로 들어가는 양 = EP 두께 (안 만들면 0)
    def ep_shift
      @cab && @cab[:on] ? Parts::CAB_T.to_f : 0.0
    end

    def find
      return nil unless @ip && @ip.valid?
      f = @ip.face
      pt = @ip.position
      if f
        n = f.normal.transform(@ip.transformation)
        return nil if n.length.to_f <= 0
        n.normalize!
        return nil if n.z.abs < 0.8
      end
      # 냉장고장을 같이 만들 때는 찍은 점에 왼쪽 EP 의 바깥 뒤 모서리가 붙는다 (EP 가 찍은 점을 넘어가지 않게 EP 두께만큼 안으로)
      Geom::Transformation.new(pt) * Geom::Transformation.rotation(ORIGIN, Z_AXIS, DabinAppliance.rot * Math::PI / 180.0) *
        Geom::Transformation.new(Geom::Point3d.new(ep_shift * MM, 0, 0))
    rescue StandardError => e
      DabinAppliance.log("자리 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    def onMouseMove(_flags, x, y, view)
      @ip.pick(view, x, y)
      @side = beside(view, x, y)
      @hit = @side || find
      view.invalidate
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @hit
        [[-100, -[@lay[:gd], @lay[:dmax] + 60].max - 400, 0], [@lay[:gw] + 100, 100, [@lay[:gh], @cab[:h]].max + 100]].each { |q| bb.add(Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM).transform(@hit)) }
      end
      bb
    end

    # 가전 한 대의 미리보기: 크기 상자(파란 선), 문 나눔(앞면의 가는 선, 점선 꼭짓점 = 경첩 쪽), 앞쪽(주황 굵은 선)
    def draw_unit(view, pk, x0, y0, at)
      w = pk[:w]; h = pk[:h]; d = pk[:d]
      p3 = lambda { |px, py, pz| at.call(x0 + px, y0 + py, pz) }
      rgb = Parts::COLORS[pk[:color]][1]
      view.line_stipple = ''
      view.drawing_color = Sketchup::Color.new(40, 110, 230, 60)
      view.draw(GL_POLYGON, [p3.call(0, 0, 0), p3.call(w, 0, 0), p3.call(w, -d, 0), p3.call(0, -d, 0)])
      view.drawing_color = Sketchup::Color.new(rgb[0], rgb[1], rgb[2], 170)
      view.draw(GL_POLYGON, [p3.call(0, -d, 0), p3.call(w, -d, 0), p3.call(w, -d, h), p3.call(0, -d, h)])
      view.line_width = 2
      view.drawing_color = Sketchup::Color.new(30, 90, 200)
      [0.0, h].each { |z| view.draw(GL_LINE_LOOP, [p3.call(0, 0, z), p3.call(w, 0, z), p3.call(w, -d, z), p3.call(0, -d, z)]) }
      view.draw(GL_LINES, [[0, 0], [w, 0], [w, -d], [0, -d]].flat_map { |x, y| [p3.call(x, y, 0), p3.call(x, y, h)] })
      view.line_width = 1
      Parts.doors(pk[:type], w, h, pk[:hinge]).each do |_nm, dx0, dx1, z0, z1, hg|
        view.draw(GL_LINE_LOOP, [p3.call(dx0, -d, z0), p3.call(dx1, -d, z0), p3.call(dx1, -d, z1), p3.call(dx0, -d, z1)])
        next unless hg
        hx = hg == 'L' ? dx0 : dx1; ox = hg == 'L' ? dx1 : dx0
        view.line_stipple = '-'
        view.draw(GL_LINE_STRIP, [p3.call(ox, -d, z0), p3.call(hx, -d, (z0 + z1) / 2.0), p3.call(ox, -d, z1)])
        view.line_stipple = ''
      end
      view.line_width = 5
      view.drawing_color = Sketchup::Color.new(240, 120, 20)
      view.draw(GL_LINES, [p3.call(0, -d, 0), p3.call(w, -d, 0)])
    end

    # 미리보기: 가전들 + 냉장고장 안쪽 가이드(초록 점선 상자) + 앞쪽 화살표 + 기준점(빨간 점)
    def draw(view)
      @ip.draw(view) if @ip && @ip.display?
      return unless @hit
      at = lambda { |px, py, pz| Geom::Point3d.new(px * MM, py * MM, pz * MM).transform(@hit) }
      @us.each_with_index { |pk, i| draw_unit(view, pk, @lay[:xs][i], @lay[:ys][i], at) }
      gw = @lay[:gw]; gh = @lay[:gh]; gd = @lay[:gd]
      green = Sketchup::Color.new(20, 150, 90)
      view.line_stipple = '-'
      view.line_width = 2
      view.drawing_color = green
      [0.0, gh].each { |z| view.draw(GL_LINE_LOOP, [at.call(0, 0, z), at.call(gw, 0, z), at.call(gw, -gd, z), at.call(0, -gd, z)]) }
      view.draw(GL_LINES, [[0, 0], [gw, 0], [gw, -gd], [0, -gd]].flat_map { |x, y| [at.call(x, y, 0), at.call(x, y, gh)] })
      view.line_stipple = ''
      # 냉장고장: EP 양쪽, 위 장 문, 몰딩 (갈색 선)
      if @cab[:on]
        hh = [@cab[:h], gh + 120.0].max
        brown = Sketchup::Color.new(150, 95, 40)
        view.line_width = 2
        Parts.cabinet(@us, @lay[:xs], gw, gh, gd, hh, @cab[:mould], @lay[:hmax], @cab[:gap]).each do |_nm, k, x0, x1, y0, y1, z0, z1|
          next if k == :cbody
          view.drawing_color = k == :ep ? Sketchup::Color.new(200, 160, 110, 70) : Sketchup::Color.new(240, 236, 228, 170)
          view.draw(GL_POLYGON, [at.call(x0, y0, z0), at.call(x1, y0, z0), at.call(x1, y0, z1), at.call(x0, y0, z1)])
          view.drawing_color = brown
          view.draw(GL_LINE_LOOP, [at.call(x0, y0, z0), at.call(x1, y0, z0), at.call(x1, y0, z1), at.call(x0, y0, z1)])
          next unless k == :ep
          view.draw(GL_LINE_LOOP, [at.call(x0, y0, 0), at.call(x1, y0, 0), at.call(x1, y1, 0), at.call(x0, y1, 0)])
          view.draw(GL_LINE_LOOP, [at.call(x0, y0, z1), at.call(x1, y0, z1), at.call(x1, y1, z1), at.call(x0, y1, z1)])
        end
      end
      orange = Sketchup::Color.new(240, 120, 20)
      view.line_width = 3
      view.drawing_color = orange
      a1 = at.call(gw / 2.0, -gd - 300.0, 0)
      view.draw(GL_LINES, [at.call(gw / 2.0, -gd, 0), a1, a1, at.call(gw / 2.0 - 70.0, -gd - 200.0, 0), a1, at.call(gw / 2.0 + 70.0, -gd - 200.0, 0)])
      view.draw_points([at.call(@side ? 0 : -ep_shift, 0, 0)], 10, 2, Sketchup::Color.new(220, 40, 40))
      text = lambda do |pt, str, col, dy|
        sc = view.screen_coords(pt)
        begin
          view.draw_text(Geom::Point3d.new(sc.x + 10, sc.y + dy, 0), str, color: col, size: 12, bold: true)
        rescue StandardError
          view.draw_text(Geom::Point3d.new(sc.x + 10, sc.y + dy, 0), str)
        end
      end
      text.call(a1, '앞 (문)', orange, -8)
      top = @cab[:on] ? [@cab[:h], gh + 120.0].max : gh
      n1 = lambda { |v| (v * 10).round % 10 == 0 ? v.round.to_s : v.round(1).to_s }
      text.call(at.call(gw / 2.0, -gd, top), "냉장고장 전체  가로 #{n1.call(gw + 36)} (EP 18T 양쪽 포함) × 최종 높이 #{top.round}", Sketchup::Color.new(150, 95, 40), -70) if @cab[:on]
      text.call(at.call(gw / 2.0, -gd, top), "냉장고장 안쪽  가로 #{n1.call(gw)} × 높이 #{gh.round} × 깊이 #{gd.round}", green, -52)
      gtxt = "옆판(EP)과 틈 #{n1.call(@lay[:lg])}" + (@lay[:lg] != @lay[:rg] ? "·#{n1.call(@lay[:rg])}" : '') + (@lay[:gaps].empty? ? '' : "  ·  제품 사이 #{@lay[:gaps].map { |v| n1.call(v) }.uniq.join('·')}")
      text.call(at.call(gw / 2.0, -gd, top), gtxt, green, -34)
      text.call(at.call(gw / 2.0, -gd, top), title + (@side ? '  ← 옆에 나란히 붙임' : ''), Sketchup::Color.new(30, 40, 60), -16)
    end

    def onLButtonDown(_flags, x, y, view)
      @ip.pick(view, x, y)
      @side = beside(view, x, y)
      tr = @side || find
      unless tr
        UI.beep
        Sketchup.status_text = '바닥처럼 위를 보는 면에 마우스를 올린 뒤 클릭하세요.'
        return
      end
      model = view.model
      model.start_operation(@us.size > 1 ? '가전 조합 넣기' : '가전 넣기', true)
      begin
        @us.each_with_index do |pk, i|
          d = Builder.definition(model, pk)
          t = tr * Geom::Transformation.new(Geom::Point3d.new(@lay[:xs][i] * MM, @lay[:ys][i] * MM, 0))
          inst = model.active_entities.add_instance(d, model.edit_transform.inverse * t)
          inst.set_attribute(DICT, 'item', 'fridge')
          inst.set_attribute(DICT, 'w', pk[:w])
          inst.set_attribute(DICT, 'd', pk[:d])
        end
        Builder.cabinet(model, model.active_entities, @us, @lay, @cab, model.edit_transform.inverse * tr) if @cab[:on]
        model.commit_operation
        @hit = nil
        o = tr.origin
        DabinAppliance.log("냉장고장: 최종 높이 #{@cab[:h].round} 몰딩 #{@cab[:mould]} 틈 #{@cab[:gap].round}") if @cab[:on]
        DabinAppliance.log("넣기: #{@us.map { |pk| DabinAppliance.label(pk) }.join(' + ')} | 장 안쪽 #{@lay[:gw].round}×#{@lay[:gh].round}×#{@lay[:gd].round} | 자리 #{[o.x, o.y, o.z].map { |v| (v.to_f * 25.4).round }.inspect} | 방향 #{DabinAppliance.rot}")
      rescue StandardError => e
        model.abort_operation
        DabinAppliance.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.messagebox("가전을 넣지 못했습니다.\n#{e.message}")
      end
      view.invalidate
    end
  end

  # ---------------------------------------------------------------
  # 설정창: 품번을 치거나 목록에서 고른다
  # ---------------------------------------------------------------
  module Panel
    def self.icon_data
      pth = File.join(File.dirname(__FILE__), 'icon.png')
      return '' unless File.exist?(pth)
      'data:image/png;base64,' + [File.binread(pth)].pack('m0')
    end

    def self.html
      pk = DabinAppliance.pick
      combo = begin
        raw = Sketchup.read_default(DICT, 'combo', '').to_s
        raw.empty? ? '[]' : JSON.parse(raw.gsub("'", '"')).to_json
      rescue StandardError
        '[]'
      end
      cb = DabinAppliance.cab
      rows = Data::FRIDGES.map { |f| { id: f[:id], brand: f[:brand], name: f[:name], codes: f[:codes], ex: f[:ex], w: f[:w], h: f[:h], d: f[:d], type: f[:type], eg: f[:eg], fm: f[:fm] ? true : false, fs: f[:fs] ? true : false, oh: f[:oh], od: f[:od] } }.to_json
      c = Parts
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
.left{width:430px;display:flex;flex-direction:column;min-height:0}
.right{flex:1;display:flex;flex-direction:column;min-height:0;overflow-y:auto}
label{display:block;font-size:12px;color:#5d6877;margin:0 0 5px;font-weight:bold}
input[type=text],input[type=number]{width:100%;border:1px solid #cfd6e0;border-radius:8px;padding:7px 10px;font-size:14px;font-family:inherit;background:#fff;color:#1f2733}
input:focus{outline:2px solid #8fb2f0;border-color:#8fb2f0}
.msg{font-size:12px;margin:5px 0 8px;min-height:17px;color:#7a8494}
.msg.ok{color:#1b7a3d}.msg.no{color:#b5531a}
.grid{flex:1;overflow-y:auto;display:grid;grid-template-columns:repeat(3,1fr);gap:8px;align-content:start;padding:2px 4px 8px 2px}
.card{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:6px 6px 7px;cursor:pointer;text-align:center}
.card:hover{border-color:#1f64d6;box-shadow:0 2px 6px rgba(31,100,214,.22)}
.card.hit{border:2px solid #1b7a3d;background:#f1faf4}
.card svg{display:block;margin:0 auto}
.card b{display:block;font-size:12px;line-height:1.3;margin-top:3px;min-height:31px}
.card span{display:block;font-size:11px;color:#7a8494}
.card em{display:block;font-style:normal;font-size:11px;color:#1f64d6;font-weight:bold;margin-top:2px}
.view{background:#fff;border:1px solid #dde2ea;border-radius:12px;text-align:center;padding-bottom:6px}
.cap{font-size:12px;color:#7a8494;margin:7px 0 0}
#guide{font-size:12.5px;color:#4a5564;line-height:1.6;padding:6px 12px 2px;text-align:left}
.chip{display:inline-flex;align-items:center;gap:5px;background:#fff;border:1px solid #cfd6e0;border-radius:14px;padding:3px 8px;font-size:12px;margin:0 5px 5px 0;cursor:pointer}
.chip.on{border:2px solid #1f64d6;background:#e6efff}
.chip i{width:11px;height:11px;border-radius:50%;border:1px solid #aab2be;display:inline-block}
.chip b{color:#b5531a;cursor:pointer;padding:0 2px;font-size:14px}
.none{font-size:12px;color:#8a93a1}
.box{margin-top:9px}
.edit{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:9px 11px 4px;margin-top:2px}
.erow{display:flex;align-items:center;gap:8px;margin-bottom:7px}
.erow>span{width:62px;flex:none;font-size:12px;color:#5d6877;font-weight:bold}
.sw{display:flex;flex-wrap:wrap;gap:5px;flex:1}
.sw button{width:20px;height:20px;border-radius:50%;border:1px solid #aab2be;cursor:pointer;padding:0}
.sw button.on{outline:3px solid #1f64d6;outline-offset:1px}
.seg{display:flex;background:#e3e7ee;border-radius:8px;padding:3px;gap:3px;flex:1}
.seg button{flex:1;border:0;background:transparent;border-radius:6px;padding:5px 0;font-size:12px;font-family:inherit;color:#4a5564;cursor:pointer}
.seg button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.dims{display:flex;gap:6px;flex:1}
.dims input{padding:4px 6px;font-size:13px}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:10px 16px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.foot button.ok:disabled{background:#aab7cf;border-color:#aab7cf;cursor:default}
.foot button.clr{margin-right:auto}
</style></head><body>
<div class="head"><img src="#{icon_data}"><b>가전</b>#{DabinAppliance.kind_bar('fridge')}<span>왼쪽에서 냉장고를 클릭해 차례로 놓기 → 확인 → 바닥 클릭</span></div>
<div class="wrap">
  <div class="left">
    <label>품번으로 찾기 (치면 맞는 냉장고만 남습니다)</label>
    <input type="text" id="code" placeholder="예) RF60DB9KF2AP">
    <div class="msg" id="msg">냉장고를 클릭할 때마다 오른쪽 조합에 하나씩 놓입니다.</div>
    <div class="seg" id="brand" style="margin-bottom:8px;flex:none"></div>
    <div class="grid" id="grid"></div>
  </div>
  <div class="right">
    <div class="view">
      <div class="cap">설치 가이드 · 앞에서 본 모양 (초록 점선 = 냉장고장 안쪽)</div>
      <svg id="front" width="440" height="300" viewBox="0 0 440 300"></svg>
      <div class="cap">위에서 본 모양 · 아래쪽이 앞(문)</div>
      <svg id="plan" width="440" height="112" viewBox="0 0 440 112"></svg>
      <div id="guide"></div>
    </div>
    <div class="edit" style="margin-top:9px">
      <div class="erow"><span style="width:auto"><label style="margin:0;cursor:pointer"><input type="checkbox" id="cab"> 냉장고장 같이 만들기 (양쪽 EP 18T + 위 장)</label></span></div>
      <div id="cabopt">
      <div class="erow"><span>최종 높이</span><div class="dims"><input type="number" id="cab_h" step="10"></div><span style="width:74px">냉장고 위 틈</span><div class="dims"><input type="number" id="cab_gap" step="1"></div></div>
      <div class="erow"><span>몰딩</span><div class="seg" id="cab_mould"></div></div>
      </div>
      <div class="erow" id="fsrow"><span>프리스탠딩</span><div class="seg" id="cab_fs"></div></div>
    </div>
    <div class="box"><label>놓은 순서 (왼쪽부터) · 누르면 색·문 방향을 바꿀 수 있습니다</label><div id="combo"></div></div>
    <div class="edit" id="edit" style="display:none">
      <div class="erow"><span id="lc1">위 칸 색</span><div class="sw" id="c1"></div></div>
      <div class="erow" id="c2row"><span>아래 칸 색</span><div class="sw" id="c2"></div></div>
      <div class="erow" id="hrow"><span>문 열림</span><div class="seg" id="hinge"></div></div>
      <div class="erow"><span>크기 (mm)</span><div class="dims"><input type="number" id="w" title="가로"><input type="number" id="h" title="높이"><input type="number" id="d" title="깊이"></div></div>
    </div>
  </div>
</div>
<div class="foot"><button class="clr" onclick="combo=[];sel=-1;render();">모두 지우기</button><button onclick="sketchup.cancel()">닫기</button><button class="ok" id="okb" onclick="ok()">확인</button></div>
<script>
var rows=#{rows},cols=#{Parts::COLORS.to_json},combo=#{combo},sel=-1;
function menuOf(r){return r.fs?'fs':r.brand;}   // 메뉴: 삼성(키친핏) · LG(Fit & Max·빌트인) · 프리스탠딩(두 회사)
var brand='삼성';if(combo.length){brand=(function(){var id=combo[combo.length-1].fam;for(var i=0;i<rows.length;i++){if(rows[i].id==id)return menuOf(rows[i]);}return '삼성';})();}
function r1(v){return Math.round(v*10)/10;}
var cab=#{cb.to_json};var CB={t:#{c::CAB_T},mh:#{c::CAB_MH},show:#{c::CAB_IN_SHOW}};
var C={foot:#{c::FOOT},topc:#{c::TOPC},hg:#{c::HGAP},vg:#{c::VGAP},dt:#{c::DOOR_T}};
function el(i){return document.getElementById(i);}
function rgb(k){return 'rgb('+(cols[k]||cols.white)[1].join(',')+')';}
function famOf(id){for(var i=0;i<rows.length;i++){if(rows[i].id==id)return rows[i];}return rows[0];}
function gapBetween(a,b){var fa=famOf(a.fam),fb=famOf(b.fam);if(fa.fs||fb.fs)return 50;
  if(fa.brand=='LG'||fb.brand=='LG'){if(fa.brand==fb.brand&&fa.fm&&fb.fm)return 8;var oc=['lg_x322','lg_y322','lg_z322'],ha=oc.indexOf(a.fam)>=0&&a.hinge=='L',hb=oc.indexOf(b.fam)>=0&&b.hinge=='R';return (ha!=hb)?23:11;}
  if((a.fam=='rz24'||b.fam=='rz24')&&fa.type=='1d'&&fb.type=='1d')return a.hinge==b.hinge?15:7;return 10;}
function endGap(u){var f=famOf(u.fam);
  if(f.brand=='삼성'&&!f.fs&&combo.some(function(x){var fx=famOf(x.fam);return fx.brand=='삼성'&&fx.eg==12;}))return 12;
  return f.eg;}
function match(code){var c=code.toUpperCase().replace(/[^A-Z0-9]/g,''),best=null,len=0;
  rows.forEach(function(r){r.codes.forEach(function(k){if(c.indexOf(k)==0&&k.length>len){best=r;len=k.length;}});});return best;}
function doors(t,w,h,hg){var zb=C.foot,zt=h-C.topc,sp=zt-zb,cx=w/2,g=C.hg/2,v=C.vg/2;
  if(t=='2d'){var zs=zb+sp*0.40;return [[0,w,zb,zs-g,hg],[0,w,zs+g,zt,hg]];}
  if(t=='sbs')return [[0,cx-v,zb,zt,'L'],[cx+v,w,zb,zt,'R']];
  if(t=='4d'){var z4=zb+sp*0.40;return [[0,cx-v,zb,z4-g,'L'],[cx+v,w,zb,z4-g,'R'],[0,cx-v,z4+g,zt,'L'],[cx+v,w,z4+g,zt,'R']];}
  var z1=zb+sp*0.25,z2=zb+sp*0.50;
  if(t=='k3')return [[0,w,zb,z1-g,null],[0,w,z1+g,z2-g,null],[0,w,z2+g,zt,hg]];
  if(t=='k4')return [[0,w,zb,z1-g,null],[0,w,z1+g,z2-g,null],[0,cx-v,z2+g,zt,'L'],[cx+v,w,z2+g,zt,'R']];
  return [[0,w,zb,zt,hg]];}
// 냉장고 한 대를 앞에서 본 그림 (ux,oy = 왼쪽 아래 자리, k = 배율)
function unitSvg(u,t,ux,oy,k,mark){var o='',line='#4a5564';
  o+='<rect x="'+(ux+2*k)+'" y="'+(oy-u.h*k)+'" width="'+((u.w-4)*k)+'" height="'+(u.h*k)+'" fill="#2b2d31"/>';
  doors(t,u.w,u.h,u.hinge).forEach(function(q){var xx=ux+q[0]*k,y=oy-q[3]*k,ww=(q[1]-q[0])*k,hh=(q[3]-q[2])*k,topr=Math.abs(q[3]-(u.h-C.topc))<0.01;
    o+='<rect x="'+xx+'" y="'+y+'" width="'+ww+'" height="'+hh+'" rx="1.2" fill="'+rgb(topr?u.c1:u.c2)+'" stroke="'+line+'" stroke-width="0.8"/>';
    if(!mark)return;
    if(q[4]){var hx=q[4]=='L'?xx:xx+ww,px=q[4]=='L'?xx+ww:xx;o+='<polyline points="'+px+','+y+' '+hx+','+(y+hh/2)+' '+px+','+(y+hh)+'" fill="none" stroke="#8d96a3" stroke-width="0.9" stroke-dasharray="5 4"/>';}
    else{o+='<line x1="'+(xx+ww*0.3)+'" y1="'+(y+hh/2)+'" x2="'+(xx+ww*0.7)+'" y2="'+(y+hh/2)+'" stroke="#aab1bb" stroke-width="1"/>';}});
  return o;}
function grid(){var code=el('code').value.trim(),m=code?match(code):null,h='';
  if(m)brand=menuOf(m);
  var bh='';[['삼성','삼성'],['LG','LG'],['fs','프리스탠딩']].forEach(function(it){bh+='<button data-k="'+it[0]+'" class="'+(it[0]==brand?'on':'')+'">'+it[1]+'</button>';});
  el('brand').innerHTML=bh;Array.prototype.forEach.call(el('brand').children,function(b){b.onclick=function(){brand=b.getAttribute('data-k');el('code').value='';grid();};});
  rows.forEach(function(r){if(m&&m.id!=r.id)return;if(!m&&menuOf(r)!=brand)return;
    var k=92/r.h,dc=(r.brand=='LG'?'lwhite':'white'),u={w:r.w,h:r.h,d:r.d,hinge:'L',c1:dc,c2:dc};
    h+='<div class="card'+(m?' hit':'')+'" data-k="'+r.id+'"><svg width="118" height="98" viewBox="0 0 118 98">'+unitSvg(u,r.type,59-r.w*k/2,95,k,false)+'</svg><b>'+(r.fs?r.brand+' ':'')+r.name.replace('비스포크 ','').replace('디오스 ','').replace(' 프리스탠딩','')+'</b><span>'+r.w+' × '+r.h+' × '+r.d+'</span><em>'+(m?'＋ 이 품번으로 놓기':r.codes.join(' · '))+'</em></div>';});
  el('grid').innerHTML=h;
  Array.prototype.forEach.call(el('grid').children,function(b){b.onclick=function(){add(b.getAttribute('data-k'));};});
  var ms=el('msg');
  if(!code){ms.textContent='냉장고를 클릭할 때마다 오른쪽 조합에 하나씩 놓입니다.';ms.className='msg';}
  else if(m){ms.textContent='표에 있음: '+m.name+' · 클릭하면 이 품번으로 놓입니다.';ms.className='msg ok';}
  else{ms.textContent='표에 없는 품번입니다. 비슷한 종류를 클릭해 놓은 뒤 오른쪽에서 크기를 고치세요.';ms.className='msg no';}}
function add(id){var r=famOf(id),code=el('code').value.trim().toUpperCase().replace(/[^A-Z0-9-]/g,''),m=code?match(code):null,hg='L';
  if(r.type=='1d'&&/^R[RZQW][0-9][0-9][A-Z][0-9]/.test(code)){var t=code.substr(6,1);if(t=='9')hg='R';}
  if(r.brand=='LG'&&r.type=='1d'&&code.length>=7)hg=/K$/.test(code)?'L':'R';   // LG: 끝이 K 면 우열림, 아니면 좌열림
  var last=combo.length?combo[combo.length-1]:null,dc=(r.brand=='LG'?'lwhite':'white');
  if(last&&famOf(last.fam).brand!=r.brand)last=null;
  combo.push({fam:id,code:code,w:r.w,h:r.h,d:r.d,hinge:hg,c1:last?last.c1:dc,c2:last?last.c2:dc});
  sel=combo.length-1;el('code').value='';grid();render();}
function layout(){var lg=Math.max(endGap(combo[0]),endGap(combo[combo.length-1])),rg=lg,xs=[];if(combo.some(function(u){return famOf(u.fam).fs;})){lg=endGap(combo[0]);rg=endGap(combo[combo.length-1]);}var gaps=[],x=lg,hm=0,dm=0,sum=0;
  combo.forEach(function(u,i){xs.push(x);x+=u.w;hm=Math.max(hm,u.h);dm=Math.max(dm,u.d);sum+=u.w;if(combo[i+1]){var g=gapBetween(u,combo[i+1]);gaps.push(g);x+=g;}});
  var oh=0,od=0,df=0;combo.forEach(function(u){var f=famOf(u.fam);oh=Math.max(oh,f.oh);od=Math.max(od,f.od);if(!f.fs)df=Math.max(df,u.d);});
  var gd=Math.max(od,df+2)+#{DabinAppliance::BACK_ROOM};if(cab.fs=='flush')combo.forEach(function(u){if(famOf(u.fam).fs)gd=Math.max(gd,u.d+#{DabinAppliance::FS_BACK});});
  var back=combo.map(function(u){return (gd-u.d>=#{DabinAppliance::BACK_ROOM})?gd-u.d:#{DabinAppliance::FS_BACK};}),out=0;
  combo.forEach(function(u,i){out=Math.max(out,back[i]+u.d-gd);});
  return {xs:xs,gaps:gaps,lg:lg,rg:rg,gw:r1(x+rg),gh:Math.max(oh,hm+5),gd:gd,sum:sum,back:back,out:out};}
function sw(id,cur,fn){var h='',bn=combo[sel]?famOf(combo[sel].fam).brand:'삼성';Object.keys(cols).forEach(function(k){if(cols[k][2]!=bn)return;h+='<button title="'+cols[k][0]+'" data-k="'+k+'" class="'+(k==cur?'on':'')+'" style="background:'+rgb(k)+'"></button>';});
  el(id).innerHTML=h;Array.prototype.forEach.call(el(id).children,function(b){b.onclick=function(){fn(b.getAttribute('data-k'));render();};});}
function editor(){var u=combo[sel];el('edit').style.display=u?'':'none';if(!u)return;var t=famOf(u.fam).type,one=(t=='1d');
  el('lc1').textContent=one?'패널 색':'위 칸 색';el('c2row').style.display=one?'none':'';
  sw('c1',u.c1,function(k){u.c1=k;if(one)u.c2=k;});sw('c2',u.c2,function(k){u.c2=k;});
  el('hrow').style.display=(['1d','2d','k3'].indexOf(t)>=0)?'':'none';
  var h='';[['L','오른쪽이 열림 (경첩 왼쪽)'],['R','왼쪽이 열림 (경첩 오른쪽)']].forEach(function(it){h+='<button data-k="'+it[0]+'" class="'+(it[0]==u.hinge?'on':'')+'">'+it[1]+'</button>';});
  el('hinge').innerHTML=h;Array.prototype.forEach.call(el('hinge').children,function(b){b.onclick=function(){u.hinge=b.getAttribute('data-k');render();};});
  ['w','h','d'].forEach(function(i){if(document.activeElement!=el(i))el(i).value=u[i];});}
function chips(){var h='';combo.forEach(function(u,i){var r=famOf(u.fam);h+='<span class="chip'+(i==sel?' on':'')+'" data-i="'+i+'"><i style="background:'+rgb(u.c1)+'"></i>'+(i+1)+'. '+(u.code||r.name.replace('비스포크 ','').replace(' 키친핏',''))+' · '+u.w+'<b data-x="'+i+'">×</b></span>';});
  el('combo').innerHTML=h||'<span class="none">아직 없음 · 왼쪽에서 냉장고를 클릭하세요</span>';
  Array.prototype.forEach.call(el('combo').querySelectorAll('.chip'),function(b){b.onclick=function(){sel=parseInt(b.getAttribute('data-i'),10);render();};});
  Array.prototype.forEach.call(el('combo').querySelectorAll('b'),function(b){b.onclick=function(e){e.stopPropagation();combo.splice(parseInt(b.getAttribute('data-x'),10),1);sel=Math.min(sel,combo.length-1);render();};});}
function cabUi(){el('cab').checked=cab.on;el('cabopt').style.display=cab.on?'':'none';
  if(document.activeElement!=el('cab_h'))el('cab_h').value=cab.h;if(document.activeElement!=el('cab_gap'))el('cab_gap').value=cab.gap;
  var h='';[['none','무몰딩'],['in','속몰딩'],['out','노출몰딩']].forEach(function(it){h+='<button data-k="'+it[0]+'" class="'+(it[0]==cab.mould?'on':'')+'">'+it[1]+'</button>';});
  el('cab_mould').innerHTML=h;Array.prototype.forEach.call(el('cab_mould').children,function(b){b.onclick=function(){cab.mould=b.getAttribute('data-k');render();};});
  el('fsrow').style.display=combo.some(function(u){return famOf(u.fam).fs;})?'':'none';
  var f='';[['out','냉장고가 앞으로 나옴 (장 깊이 보통)'],['flush','장을 깊게 해서 앞선 맞춤']].forEach(function(it){f+='<button data-k="'+it[0]+'" class="'+(it[0]==cab.fs?'on':'')+'">'+it[1]+'</button>';});
  el('cab_fs').innerHTML=f;Array.prototype.forEach.call(el('cab_fs').children,function(b){b.onclick=function(){cab.fs=b.getAttribute('data-k');render();};});}
function render(){chips();editor();cabUi();var line='#4a5564',red='#e0563f',grn='#14965a',o='',p='';
  el('okb').disabled=!combo.length;el('okb').textContent=combo.length>1?combo.length+'대 조합 넣기':'확인';
  o+='<rect x="0" y="274" width="440" height="26" fill="#dfe3e9"/><line x1="0" y1="274" x2="440" y2="274" stroke="#8f98a6" stroke-width="1.5"/>';
  p+='<rect x="0" y="0" width="440" height="112" fill="#dfe3e9"/>';
  if(!combo.length){o+='<text x="220" y="140" font-size="14" fill="#8a93a1" text-anchor="middle">왼쪽에서 냉장고를 클릭하면 여기에 놓입니다</text>';el('front').innerHTML=o;el('plan').innerHTML=p;el('guide').innerHTML='';return;}
  var L=layout(),HH=cab.on?Math.max(cab.h,L.gh+120):L.gh,TW=L.gw+(cab.on?36:0);
  var k=Math.min(238/HH,424/TW),ox=220-L.gw*k/2,oy=274,blu='#1f64d6',gy=oy-HH*k,brn='#96602a';
  if(cab.on){var hm=0;combo.forEach(function(u){hm=Math.max(hm,u.h);});
    var btop=cab.mould=='none'?HH:HH-CB.mh,dtop=cab.mould=='none'?HH-3:(cab.mould=='in'?HH-CB.show:HH-CB.mh-3),zb=hm+cab.gap;
    o+='<rect x="'+(ox-18*k)+'" y="'+(oy-HH*k)+'" width="'+(18*k)+'" height="'+(HH*k)+'" fill="#e6dccb" stroke="'+brn+'" stroke-width="1"/><rect x="'+(ox+L.gw*k)+'" y="'+(oy-HH*k)+'" width="'+(18*k)+'" height="'+(HH*k)+'" fill="#e6dccb" stroke="'+brn+'" stroke-width="1"/>';
    o+='<rect x="'+ox+'" y="'+(oy-HH*k)+'" width="'+(L.gw*k)+'" height="'+((HH-Math.max(L.gh,zb))*k)+'" fill="#cfc6b6"/>';
    if(cab.mould!='none')o+='<rect x="'+ox+'" y="'+(oy-HH*k)+'" width="'+(L.gw*k)+'" height="'+(CB.mh*k)+'" fill="'+(cab.mould=='in'?'#b9ad98':'#efe9dc')+'" stroke="'+brn+'" stroke-width="0.9"/>';
    var bs=[0];combo.forEach(function(u,i){var t=famOf(u.fam).type;if(t=='4d'||t=='k4'||t=='sbs')bs.push(L.xs[i]+u.w/2);if(combo[i+1])bs.push((L.xs[i]+u.w+L.xs[i+1])/2);});bs.push(L.gw);
    for(var j=0;j<bs.length-1;j++){var dx0=bs[j]+(j==0?2:1.5),dx1=bs[j+1]-(j==bs.length-2?2:1.5);
      o+='<rect x="'+(ox+dx0*k)+'" y="'+(oy-dtop*k)+'" width="'+((dx1-dx0)*k)+'" height="'+((dtop-zb)*k)+'" fill="#efe9dc" stroke="'+brn+'" stroke-width="0.9"/>';}
    o+='<text x="'+(ox-18*k-4)+'" y="'+(oy-HH*k/2)+'" font-size="11" font-weight="bold" fill="'+brn+'" text-anchor="end">EP 18</text><text x="'+(ox+L.gw*k+18*k+4)+'" y="'+(oy-HH*k/2-7)+'" font-size="11" font-weight="bold" fill="'+brn+'">최종</text><text x="'+(ox+L.gw*k+18*k+4)+'" y="'+(oy-HH*k/2+7)+'" font-size="11" font-weight="bold" fill="'+brn+'">'+HH+'</text>';}
  combo.forEach(function(u,i){var ux=ox+L.xs[i]*k;
    o+='<g data-i="'+i+'" style="cursor:pointer">'+unitSvg(u,famOf(u.fam).type,ux,oy,k,true)+'</g>';
    if(i==sel)o+='<rect x="'+(ux-1)+'" y="'+(oy-u.h*k-1)+'" width="'+(u.w*k+2)+'" height="'+(u.h*k+2)+'" fill="none" stroke="#1f64d6" stroke-width="2.4"/>';
    o+='<text x="'+(ux+u.w*k/2)+'" y="'+(oy-u.h*k+16)+'" font-size="11.5" font-weight="bold" fill="'+red+'" stroke="#fff" stroke-width="3" paint-order="stroke" text-anchor="middle" pointer-events="none">'+u.w+'</text>';
    if(combo[i+1]){var gx=ux+u.w*k+L.gaps[i]*k/2;o+='<line x1="'+gx+'" y1="'+(gy-9)+'" x2="'+gx+'" y2="'+(gy+16)+'" stroke="'+blu+'" stroke-width="1.2"/><text x="'+gx+'" y="'+(gy-13)+'" font-size="11.5" font-weight="bold" fill="'+blu+'" text-anchor="middle">틈 '+L.gaps[i]+'</text>';}});
  var ex0=ox+L.lg*k/2,ex1=ox+L.gw*k-L.rg*k/2;
  o+='<line x1="'+ex0+'" y1="'+(gy-9)+'" x2="'+ex0+'" y2="'+(gy+16)+'" stroke="'+grn+'" stroke-width="1.2"/><text x="'+(ex0+3)+'" y="'+(gy-13)+'" font-size="11.5" font-weight="bold" fill="'+grn+'" text-anchor="end">EP 틈 '+L.lg+'</text>';
  o+='<line x1="'+ex1+'" y1="'+(gy-9)+'" x2="'+ex1+'" y2="'+(gy+16)+'" stroke="'+grn+'" stroke-width="1.2"/><text x="'+(ex1-3)+'" y="'+(gy-13)+'" font-size="11.5" font-weight="bold" fill="'+grn+'" text-anchor="start">EP 틈 '+L.rg+'</text>';
  var gy2=oy-L.gh*k;
  o+='<rect x="'+ox+'" y="'+gy2+'" width="'+(L.gw*k)+'" height="'+(L.gh*k)+'" fill="none" stroke="'+grn+'" stroke-width="1.4" stroke-dasharray="6 4" pointer-events="none"/>';
  o+='<text x="220" y="'+(oy+12)+'" font-size="12" font-weight="bold" fill="'+grn+'" text-anchor="middle">냉장고장 안쪽 가로 '+L.gw+'</text><text x="220" y="'+(oy+24)+'" font-size="11" font-weight="bold" fill="'+red+'" text-anchor="middle">제품 가로 합 '+L.sum+'</text>';
  el('front').innerHTML=o;
  Array.prototype.forEach.call(el('front').querySelectorAll('g'),function(g){g.onclick=function(){sel=parseInt(g.getAttribute('data-i'),10);render();};});
  var s2=Math.min(424/(L.gw+36),76/(L.gd+L.out)),px0=220-L.gw*s2/2,py0=8;
  if(cab.on){p+='<rect x="'+(px0-18*s2)+'" y="'+py0+'" width="'+(18*s2)+'" height="'+(L.gd*s2)+'" fill="#e6dccb" stroke="#96602a" stroke-width="1"/><rect x="'+(px0+L.gw*s2)+'" y="'+py0+'" width="'+(18*s2)+'" height="'+(L.gd*s2)+'" fill="#e6dccb" stroke="#96602a" stroke-width="1"/>';}
  combo.forEach(function(u,i){var ux=px0+L.xs[i]*s2;
    var uy=py0+L.back[i]*s2;
    p+='<rect x="'+(ux+2*s2)+'" y="'+uy+'" width="'+((u.w-4)*s2)+'" height="'+((u.d-C.dt-3)*s2)+'" fill="#e4e5e6" stroke="'+line+'" stroke-width="1"/>';
    p+='<rect x="'+ux+'" y="'+(uy+(u.d-C.dt)*s2)+'" width="'+(u.w*s2)+'" height="'+(C.dt*s2)+'" fill="'+rgb(u.c1)+'" stroke="#e07a14" stroke-width="1.6"/>';});
  p+='<rect x="'+px0+'" y="'+py0+'" width="'+(L.gw*s2)+'" height="'+(L.gd*s2)+'" fill="none" stroke="'+grn+'" stroke-width="1.4" stroke-dasharray="6 4"/>';
  p+='<circle cx="'+px0+'" cy="'+py0+'" r="4" fill="#dc2828"/><text x="'+(px0+8)+'" y="'+(py0+13)+'" font-size="10.5" fill="#dc2828" font-weight="bold">기준점</text>';
  p+='<text x="'+(L.out>0?px0+L.gw*s2+26:220)+'" y="'+(L.out>0?py0+L.gd*s2-3:py0+L.gd*s2+14)+'" font-size="11.5" font-weight="bold" fill="'+grn+'" text-anchor="middle">깊이 '+L.gd+'</text>';
  if(L.out>0)p+='<text x="220" y="'+(py0+(L.gd+L.out)*s2+13)+'" font-size="11.5" font-weight="bold" fill="#e0563f" text-anchor="middle">프리스탠딩은 장 앞으로 '+r1(L.out)+' 나옴</text>';
  el('plan').innerHTML=p;
  el('guide').innerHTML='냉장고장 안쪽 <b style="color:'+grn+'">가로 '+L.gw+' × 높이 '+L.gh+' × 깊이 '+L.gd+'</b> · 제품 '+combo.length+'대, 가로 합 '+L.sum+'<br><b style="color:'+blu+'">제품 사이 틈</b> '+(L.gaps.length?L.gaps.join(' · '):'-')+' '+(combo.some(function(u){return famOf(u.fam).fs;})?'':'(페어키트 연결)')+' · <b style="color:'+grn+'">옆판(EP)과 틈</b> 왼쪽 '+L.lg+', 오른쪽 '+L.rg+'<br>'+(combo.some(function(u){return famOf(u.fam).brand=='LG';})?'LG 설치가이드 기준: Fit & Max 는 옆 4 · 제품 사이 8 · 높이 25년형 1,875 / 26년형 1,869 이상 · 빌트인 타입(M625)·구형 컨버터블·모던엣지는 옆 16.5 · 제품 사이 11 (컨버터블 손잡이가 옆 제품 경첩 쪽을 보면 23) · 높이 1,880 이상 · 깊이 700 이상(720 권장)':'삼성 기준: 제품 사이 10 (변온 1도어는 7 또는 15) · EP 틈은 4도어 조합 12, 1·2도어만 5, 키친핏 Max 4 · 높이 1,900 이상, 깊이 700 이상')+(combo.some(function(u){return famOf(u.fam).fs;})?' · <b style="color:#e0563f">프리스탠딩: 옆 50 · 뒤 50 띄움, 다른 제품과 페어(세트) 설치 불가 (제조사 안내)'+(cab.fs=='flush'?' · 장 깊이 = 제품 깊이 + 50 으로 문 앞과 장 앞선을 맞춤':' · 장 깊이는 보통대로, 냉장고가 앞으로 나옴')+'</b>':'')+' · 깊이는 뒤 여유 #{DabinAppliance::BACK_ROOM.round} 을 더한 값 · 냉장고 문 앞은 장 앞 라인에 맞춥니다'+(cab.on?'<br><b style="color:#96602a">냉장고장 전체</b> 가로 '+r1(L.gw+36)+' (EP 18T 양쪽 포함) × 최종 높이 '+HH+' · 위 장 문 '+(function(){var n=0;combo.forEach(function(u){var t=famOf(u.fam).type;n+=(t=='4d'||t=='k4'||t=='sbs')?2:1;});return n;})()+'짝 · 냉장고와 위 장 문 사이 틈 '+cab.gap:'');}
function ok(){if(!combo.length)return;var u=combo[0];sketchup.apply(u.code,u.fam,u.w,u.h,u.d,u.hinge,u.c1,u.c2,JSON.stringify(combo),cab.on?'true':'false',cab.h,cab.mould,cab.gap,cab.fs);}
el('code').oninput=grid;
el('cab').onchange=function(){cab.on=el('cab').checked;render();};
el('cab_h').oninput=function(){var v=parseFloat(el('cab_h').value);if(v>1000){cab.h=v;render();}};
el('cab_gap').oninput=function(){var v=parseFloat(el('cab_gap').value);if(v>=0&&v<=200){cab.gap=v;render();}};
el('code').addEventListener('keydown',function(e){if(e.key=='Enter'){var m=match(el('code').value);if(m)add(m.id);}});
['w','h','d'].forEach(function(i){el(i).oninput=function(){var u=combo[sel],v=parseFloat(el(i).value);if(u&&v>50){u[i]=v;render();}};});
if(combo.length)sel=combo.length-1;
grid();render();
document.addEventListener('keydown',function(e){if(e.key=='Escape')sketchup.cancel();});
</script></body></html>
      HTML
    end

    def self.show
      @dlg.close if @dlg && @dlg.visible?
      @dlg = UI::HtmlDialog.new(dialog_title: '가전', preferences_key: 'DabinAppliancePanel6',
                                width: 940, height: 960, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
      dlg = @dlg
      dlg.add_action_callback('apply') do |_ctx, code, fam, w, h, d, hinge, c1, c2, combo, cab_on, cab_h, cab_mould, cab_gap, cab_fs|
        Sketchup.write_default(DICT, 'cab', cab_on.to_s == 'true' ? 'true' : 'false')
        Sketchup.write_default(DICT, 'cab_h', cab_h.to_f > 1000 ? cab_h.to_f : 2300.0)
        Sketchup.write_default(DICT, 'cab_mould', %w[none in out].include?(cab_mould.to_s) ? cab_mould.to_s : 'none')
        Sketchup.write_default(DICT, 'cab_fs', cab_fs.to_s == 'flush' ? 'flush' : 'out')
        Sketchup.write_default(DICT, 'cab_gap', cab_gap.to_f >= 0 && cab_gap.to_f <= 200 ? cab_gap.to_f : 20.0)
        f = Data.find(fam) || Data::FRIDGES[0]
        Sketchup.write_default(DICT, 'fam', f[:id])
        Sketchup.write_default(DICT, 'code', code.to_s.gsub(/[^A-Za-z0-9\-]/, '')[0, 24])
        Sketchup.write_default(DICT, 'w', w.to_f > 50 ? w.to_f : f[:w])
        Sketchup.write_default(DICT, 'h', h.to_f > 50 ? h.to_f : f[:h])
        Sketchup.write_default(DICT, 'd', d.to_f > 50 ? d.to_f : f[:d])
        Sketchup.write_default(DICT, 'hinge', hinge.to_s == 'R' ? 'R' : 'L')
        Sketchup.write_default(DICT, 'color', Parts::COLORS.key?(c1.to_s) ? c1.to_s : 'white')
        Sketchup.write_default(DICT, 'color2', Parts::COLORS.key?(c2.to_s) ? c2.to_s : 'white')
        list = begin
          JSON.parse(combo.to_s)
        rescue StandardError
          []
        end
        list = list.select { |u| u.is_a?(Hash) && Data.find(u['fam']) }.first(8).map do |u|
          { 'fam' => u['fam'].to_s, 'code' => u['code'].to_s.gsub(/[^A-Za-z0-9\-]/, '')[0, 24], 'w' => u['w'].to_f, 'h' => u['h'].to_f, 'd' => u['d'].to_f,
            'hinge' => u['hinge'].to_s == 'R' ? 'R' : 'L', 'c1' => u['c1'].to_s.gsub(/[^a-z]/, ''), 'c2' => u['c2'].to_s.gsub(/[^a-z]/, '') }
        end
        Sketchup.write_default(DICT, 'combo', list.empty? ? '' : list.to_json.gsub('"', "'"))
        Sketchup.focus if Sketchup.respond_to?(:focus)          # 확인을 눌러도 창은 닫지 않는다 (넣을 때마다 다시 열지 않게)
        Sketchup.active_model.select_tool(PlaceTool.new)
      end
      dlg.add_action_callback('kind') { |_ctx, k| dlg.close; DabinAppliance.open_kind(k) }
      dlg.add_action_callback('cancel') { |_ctx| dlg.close }
      dlg.set_html(html)
      dlg.center
      dlg.show
    end
  end

  def self.start
    Panel.show
  rescue StandardError => e
    log("설정창 오류: #{e.class}: #{e.message}")
    UI.messagebox("설정창을 열지 못했습니다.\n#{e.message}")
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('가전')
    cmd = UI::Command.new('가전 넣기') { DabinAppliance.start }
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '가전 넣기'
    cmd.status_bar_text = '가전(냉장고·인덕션·시스템에어컨)을 고른 뒤 클릭하면, 그 제품의 치수대로 넣습니다.'
    menu.add_item(cmd)
    tb = UI::Toolbar.new('가전')
    tb.add_item(cmd)
    tb.restore
  end
end


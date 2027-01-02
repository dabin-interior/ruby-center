# encoding: UTF-8
# 다빈 소스 보관함: 자주 쓰는 소스(그룹·컴포넌트)를 탭(폴더)별로 저장해 두고,
# 다음 작업에서 그림을 눌러 바로 불러와 넣는다.
# 소스는 루비가 알아서 보관한다. 쓰는 사람은 폴더를 신경 쓸 필요가 없다.
#   (실제 보관 자리: 루비 폴더 안 dabin_library/sources/<탭 이름>/<소스 이름>.skp + .png
#    루비 폴더를 다른 컴퓨터에 복사하면 소스도 같이 따라간다.
#    예전 자리 AppData/Roaming/DabinLibrary 에 소스가 있으면 처음 한 번 자동으로 옮겨 온다(원본은 그대로 둠))
require 'sketchup.rb'
require 'json'
require 'base64'
require 'fileutils'

module DabinLibrary
  DICT = 'DabinLibrary' unless defined?(DICT)

  # 길쭉한 봉 모양이 앞뒤(y)로 누운 채 저장된 소스인가 (슬라이드바 수전 등): 길이 900 이상이고 나머지 두 치수가 길이의 1/3 미만.
  # 젠다이용 수전처럼 벽에서 많이 나오는 것은 '높이가 가장 작다'는 기준에 안 걸려서 벽에 가로로 누웠다 → 봉 모양이면 세운다
  def self.bar_lying?(x, y, z)
    y >= 900.0 / 25.4 && x < y / 3.0 && z < y / 3.0
  end

  # 세면수전을 세면대의 수전 구멍에 맞춰 넣기
  module Basin
    MM = 1.0 / 25.4
    @holes = {}
    @foot = {}

    def self.walk(ents, tr, depth, &blk)
      ents.each do |e|
        if e.is_a?(Sketchup::Face)
          blk.call(e, tr)
        elsif depth < 3 && (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance))
          walk(e.definition.entities, tr * e.transformation, depth + 1, &blk)
        end
      end
    end

    # 세면대 윗면에 뚫린 수전 구멍들의 가운데 (정의 좌표). 윗면(꼭대기에서 80 안, 위를 보는 면)의 테두리 가운데 지름 20~60 인 둥근 고리를 구멍으로 본다
    def self.holes(defn)
      key = defn.entityID
      sig = defn.entities.length
      return @holes[key][1] if @holes[key] && @holes[key][0] == sig
      top = defn.bounds.max.z.to_f
      cnt = Hash.new(0); info = {}
      walk(defn.entities, Geom::Transformation.new, 0) do |f, tr|
        next unless f.normal.transform(tr).z > 0.9
        ps = f.vertices.map { |v| v.position.transform(tr) }
        next if ps.any? { |q| q.z < top - 80.0 * MM }
        f.edges.each do |e|
          cnt[e] += 1
          info[e] ||= e.vertices.map { |v| v.position.transform(tr) }
        end
      end
      edges = cnt.select { |_e, c| c == 1 }.keys
      rk = lambda { |q| [(q.x / (0.05 * MM)).round, (q.y / (0.05 * MM)).round, (q.z / (0.05 * MM)).round] }
      adj = Hash.new { |h, k| h[k] = [] }
      edges.each { |e| info[e].each { |q| adj[rk.call(q)] << e } }
      seen = {}; out = []
      edges.each do |e0|
        next if seen[e0]
        comp = []; stack = [e0]; seen[e0] = true
        until stack.empty?
          e = stack.pop; comp << e
          info[e].each { |q| adj[rk.call(q)].each { |o| (seen[o] = true; stack << o) unless seen[o] } }
          break if comp.size > 400
        end
        next if comp.size < 6 || comp.size > 400
        pts = comp.flat_map { |e| info[e] }
        xs = pts.map(&:x); ys = pts.map(&:y); zs = pts.map(&:z)
        w = xs.max - xs.min; h = ys.max - ys.min
        next unless w >= 20.0 * MM && w <= 60.0 * MM && h >= 20.0 * MM && h <= 60.0 * MM && (w - h).abs < 0.35 * [w, h].max
        next unless comp.all? { |e| info[e].all? { |q| adj[rk.call(q)].size == 2 } }      # 닫힌 고리
        out << Geom::Point3d.new((xs.max + xs.min) / 2.0, (ys.max + ys.min) / 2.0, zs.max)
      end
      # 같은 자리에 위아래로 겹친 고리(구멍 턱)는 맨 위 것만 남긴다
      out = out.group_by { |q| [(q.x / MM).round, (q.y / MM).round] }.values.map { |g| g.max_by(&:z) }
      @holes[key] = [sig, out]
      out
    rescue StandardError => e
      DabinLibrary.log("수전 구멍 찾기 오류: #{e.class}: #{e.message}")
      []
    end

    # 수전의 밑동 가운데(정의 좌표)와 토수구가 뻗은 방향(밑동에서 몸 가운데 쪽, 가장 가까운 축). 방향을 알 수 없으면 nil
    def self.foot(defn)
      key = defn.entityID
      return @foot[key] if @foot[key]
      b = defn.bounds
      z0 = b.min.z.to_f
      bb = Geom::BoundingBox.new
      walk(defn.entities, Geom::Transformation.new, 0) do |f, tr|
        f.vertices.each { |v| q = v.position.transform(tr); bb.add(q) if q.z < z0 + 3.0 * MM }
      end
      c = bb.empty? ? Geom::Point3d.new(b.center.x, b.center.y, z0) : Geom::Point3d.new(bb.center.x, bb.center.y, z0)
      dx = b.center.x - c.x; dy = b.center.y - c.y
      dir = nil
      if [dx.abs, dy.abs].max > 8.0 * MM
        dir = dx.abs > dy.abs ? Geom::Vector3d.new(dx > 0 ? 1 : -1, 0, 0) : Geom::Vector3d.new(0, dy > 0 ? 1 : -1, 0)
      end
      @foot[key] = [c, dir]
    end

    # 마우스가 세면대 위에 있으면 그 세면대의 구멍에 수전을 놓을 자리를 준다 (없으면 nil). spin: Tab 으로 90도씩 더 돌린 횟수
    def self.snap(defn, ip, back, spin)
      path = (ip.instance_path.to_a rescue [])
      tr = Geom::Transformation.new
      host = nil
      path.each do |e|
        next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        tr *= e.transformation
        bd = e.definition.bounds
        if [bd.width, bd.height, bd.depth].max.to_f < 1500.0 * MM && e.definition != defn
          host = e
          break
        end
      end
      return nil unless host
      hs = holes(host.definition)
      return nil if hs.empty?
      pos = ip.position
      hole = hs.min_by { |h| h.transform(tr).distance(pos) }
      hw = hole.transform(tr)
      return nil if hw.distance(pos) > 500.0 * MM
      # 세면대 정면: 구멍에서 세면대 가운데 쪽 (세면대의 가장 가까운 축)
      bc = host.definition.bounds.center
      fx = bc.x - hole.x; fy = bc.y - hole.y
      lf = fx.abs > fy.abs ? Geom::Vector3d.new(fx > 0 ? 1 : -1, 0, 0) : Geom::Vector3d.new(0, fy > 0 ? 1 : -1, 0)
      front = lf.transform(tr); front = Geom::Vector3d.new(front.x, front.y, 0)
      return nil if front.length.to_f < 1.0e-6
      front.normalize!
      c, dir = foot(defn)
      unless dir
        bl = Place::BACKS[back % 4]
        dir = Geom::Vector3d.new(-bl[0], -bl[1], 0)
      end
      up = Geom::Vector3d.new(0, 0, 1)
      ang = Math.atan2(front.y, front.x) - Math.atan2(dir.y, dir.x) + spin * Math::PI / 2.0
      rot = Geom::Transformation.rotation(Geom::Point3d.new(0, 0, 0), up, ang)
      cr = c.transform(rot)
      t = Geom::Transformation.translation(Geom::Vector3d.new(hw.x - cr.x, hw.y - cr.y, hw.z - cr.z)) * rot
      look = Geom::Vector3d.new(1, 0, 0).transform(Geom::Transformation.rotation(Geom::Point3d.new(0, 0, 0), up, Math.atan2(front.y, front.x) + spin * Math::PI / 2.0))
      into = look.reverse
      b = defn.bounds
      { tr: t, into: into, right: into.cross(up), up: up, corners: (0..7).map { |i| b.corner(i).transform(t) }, snap: true }
    rescue StandardError => e
      DabinLibrary.log("세면대 구멍 맞추기 오류: #{e.class}: #{e.message}")
      nil
    end
  end

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  def self.u8(str)
    s = str.to_s.dup
    s.force_encoding('UTF-8')
    s.valid_encoding? ? s : str.to_s.encode('UTF-8', invalid: :replace, undef: :replace)
  rescue StandardError
    str.to_s
  end

  # 예전 보관 자리 (AppData/Roaming/DabinLibrary)
  def self.old_root
    app = u8(ENV['APPDATA'].to_s)
    app = File.join(u8(Dir.home), 'AppData', 'Roaming') if app.empty? || !File.directory?(app)
    app = u8(Dir.home) unless File.directory?(app)
    File.join(app, 'DabinLibrary')
  end

  # 지금 보관 자리: 루비 폴더 안 sources (루비와 같이 옮겨 다님)
  def self.default_root
    File.join(u8(File.dirname(__FILE__)), 'sources')
  end

  # 예전 자리에 있던 소스를 새 자리로 한 번 복사 (같은 이름이 있으면 건너뜀, 원본은 지우지 않음)
  def self.migrate_old(dst)
    src = old_root
    return unless File.directory?(src)
    Dir.children(src).each do |tab|
      s = File.join(src, tab)
      next unless File.directory?(s)
      d = File.join(dst, u8(tab))
      FileUtils.mkdir_p(d)
      Dir.children(s).each do |f|
        t = File.join(d, u8(f))
        FileUtils.cp(File.join(s, f), t) unless File.exist?(t)
      end
    end
    log("old library copied from #{src}")
  rescue StandardError => e
    log("migrate error #{e.message}")
  end

  # 보관함 폴더 (없으면 만든다)
  def self.root
    r = Sketchup.read_default(DICT, 'root', '').to_s
    r = '' if !r.empty? && File.expand_path(r) == File.expand_path(old_root)
    if r.empty?
      r = default_root
      unless @migrated
        @migrated = true
        FileUtils.mkdir_p(r)
        migrate_old(r) if Dir.children(r).empty?
      end
    end
    FileUtils.mkdir_p(r) unless File.directory?(r)
    r
  end

  # 파일·폴더 이름에 못 쓰는 글자를 뺀다
  def self.clean(name)
    n = u8(name).gsub(/[\\\/:*?"<>|\r\n\t]/, ' ').strip
    n = n.sub(/\.+\z/, '')
    n[0, 60].to_s.strip
  end

  # 소스 이름을 바꾸면: 열려 있는 모델에 이미 넣어 둔 그 소스의 이름·표시도 같이 바꾸고, 바꾼 기록(옛 이름 → 새 이름)을 남긴다
  #   (기록은 다른 파일에 넣어 둔 옛 이름 소스를 제안서가 새 이름으로 적는 데 쓴다)
  def self.renamed(tab, from, to)
    f = File.join(root, '_renamed.json')
    map = (JSON.parse(File.read(f, mode: 'r:UTF-8')) rescue {})
    map = {} unless map.is_a?(Hash)
    map.each { |k, v| map[k] = to if v == from }
    map[from] = to
    map.delete(to)
    File.write(f, JSON.generate(map), mode: 'w:UTF-8')
    model = Sketchup.active_model
    return unless model
    old = "#{tab}/#{from}"
    hit = model.definitions.select do |d|
      next false if d.image?          # 도면 그림(이미지)은 소스가 아니다
      d.name.to_s.sub(/\s*#\d+\z/, '') == from || d.get_attribute(DICT, 'src').to_s == old ||
        d.instances.any? { |i| i.get_attribute(DICT, 'src').to_s == old || i.name.to_s == from }
    end
    return if hit.empty?
    model.start_operation('소스 이름 바꾸기', true)
    hit.each do |d|
      d.name = model.definitions.unique_name(to) if !d.group? && d.name.to_s.sub(/\s*#\d+\z/, '') == from
      d.set_attribute(DICT, 'src', "#{tab}/#{to}") if d.get_attribute(DICT, 'src').to_s == old
      d.instances.each do |i|
        i.name = to if i.name.to_s == from
        i.set_attribute(DICT, 'src', "#{tab}/#{to}") if i.get_attribute(DICT, 'src').to_s == old
      end
    end
    model.commit_operation
  rescue StandardError => e
    (Sketchup.active_model.abort_operation rescue nil)
    log("이름 바꾸기 반영 오류: #{e.class}: #{e.message}")
  end

  def self.tabs
    r = root
    list = Dir.children(r).map { |c| u8(c) }.select { |c| File.directory?(File.join(r, c)) && !c.start_with?('.') }.sort
    if list.empty?
      FileUtils.mkdir_p(File.join(r, '기본'))
      list = ['기본']
    end
    list
  end

  def self.cur_tab
    t = u8(Sketchup.read_default(DICT, 'tab', ''))
    list = tabs
    list.include?(t) ? t : list.first
  end

  def self.items(tab)
    dir = File.join(root, tab)
    return [] unless File.directory?(dir)
    Dir.children(dir).map { |c| u8(c) }.select { |c| c.downcase.end_with?('.skp') }.map { |c| c[0...-4] }.sort
  end

  # 제품 회사: 소스 이름에서 알아본다 (보관함 위쪽의 회사 탭)
  COMPANIES = [[/아메리칸\s*스탠다드/, '아메리칸스탠다드'], [/르그랑/, '르그랑'], [/비반트|VIVANT|\ADOT\b|트랜드/i, '비반트'], [/하츠/, '하츠'], [/에떼르노|에테르노/, '에떼르노'],
               [/라우체/, '라우체'], [/시몬스/, '시몬스'], [/자코모/, '자코모'], [/일룸/, '일룸'], [/힘펠/, '힘펠'], [/COMMAX|코맥스/i, '코맥스'], [/백조/, '백조'], [/티오람/, '티오람']].freeze unless defined?(COMPANIES)
  def self.company(name)
    c = COMPANIES.find { |re, _| name.to_s =~ re }
    c ? c[1] : '그 밖'
  end

  def self.state(tab = cur_tab)
    its = items(tab).map do |nm|
      png = File.join(root, tab, "#{nm}.png")
      img = File.exist?(png) ? 'data:image/png;base64,' + Base64.strict_encode64(File.binread(png)) : ''
      { name: nm, img: img, co: company(nm) }
    end
    { tabs: tabs.map { |t| { name: t, count: items(t).size } }, tab: tab, items: its, root: root }
  end

  # ---------------------------------------------------------------
  # 저장: 선택한 그룹·컴포넌트를 보관함 파일로
  # ---------------------------------------------------------------
  def self.save_selection(tab, name)
    model = Sketchup.active_model
    sel = model.selection.to_a.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
    if sel.empty?
      UI.messagebox("저장할 소스를 먼저 선택해 주세요.\n(그룹이나 컴포넌트를 한 번 클릭해서 선택한 뒤 저장)")
      return false
    end
    nm = clean(name)
    if nm.empty?
      nm = clean(sel.first.name)
      nm = clean(sel.first.definition.name) if nm.empty? || nm =~ /\A(Group|그룹)#?\d*\z/i
      nm = "소스 #{items(tab).size + 1}" if nm.empty? || nm =~ /\A(Group|그룹|Component|컴포넌트)#?\d*\z/i
    end
    dir = File.join(root, tab)
    FileUtils.mkdir_p(dir)
    path = File.join(dir, "#{nm}.skp")
    if File.exist?(path)
      return false unless UI.messagebox("'#{nm}' 이(가) 이미 있습니다. 덮어쓸까요?", MB_YESNO) == IDYES
    end
    ok = false
    model.start_operation('소스 보관함에 저장', true)
    begin
      # 소스의 왼쪽-앞-아래 모서리가 기준점이 되도록 옮겨 담는다 (불러올 때 마우스에 그 모서리가 붙는다)
      bb = Geom::BoundingBox.new
      sel.each { |e| bb.add(e.bounds) }
      shift = Geom::Transformation.translation(Geom::Point3d.new(0, 0, 0) - bb.min)
      tmp = model.entities.add_group
      sel.each do |e|
        inst = tmp.entities.add_instance(e.definition, shift * e.transformation)
        inst.material = e.material if e.material
        inst.name = e.name.to_s if inst.respond_to?(:name=) && !e.name.to_s.empty?
        # 하나만 저장할 때는 한 겹 더 싸이지 않게 풀어서 담는다
        inst.explode if sel.size == 1
      end
      tmp.definition.name = nm rescue nil          # 소스 안의 이름(정의 이름)도 보관함 이름과 같게 (불러오면 개체 정보에 그 이름이 나온다)
      ok = tmp.definition.save_as(path)
      tmp.definition.save_thumbnail(File.join(dir, "#{nm}.png")) if ok
    rescue StandardError => e
      log("저장 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      UI.messagebox("저장하지 못했습니다.\n#{e.class}: #{e.message}")
    ensure
      # 모델은 건드리지 않은 상태로 되돌린다 (파일만 남는다)
      model.abort_operation
    end
    # 저장한 물건의 이름도 보관함 이름으로 바꾸고, 보관함 소스라는 표시를 붙인다 (제안서가 이 이름·표시로 소스를 알아본다)
    if ok && sel.size == 1 && sel.first.valid?
      begin
        model.start_operation('소스 이름 맞추기', true)
        sel.first.name = nm
        sel.first.set_attribute(DICT, 'src', "#{tab}/#{nm}")
        model.commit_operation
      rescue StandardError => e
        model.abort_operation
        log("이름 맞추기 오류: #{e.class}: #{e.message}")
      end
    end
    if ok && sel.size == 1 && sel.first.valid?          # 미리보기 그림: 정면에서 살짝 위에서 본 모습으로 (모든 소스 같은 각도)
      rot = sel.first.transformation
      if thumb(model, sel.first.definition, File.join(dir, "#{nm}.png"), 0, rot)
        (File.write(Place.side(tab, nm), JSON.generate(Place.memo(tab, nm).merge('thumb' => 3)), encoding: 'UTF-8') rescue nil)
      end
    end
    log("저장: #{tab}/#{nm} #{ok ? '성공' : '실패'} (#{sel.size}개)")
    UI.messagebox('저장하지 못했습니다.') unless ok
    ok
  end

  # 불러오기: 마우스에 붙여서 원하는 자리에 놓는다
  # ---------------------------------------------------------------
  # 벽에 대고 넣기: 벽 면에 마우스를 대면 소스가 벽 앞으로 나오게 돌려 놓는다. Tab 으로 방향을 바꾸면 그 소스의 방향을 기억한다.
  # 이름에 '매립' 이 들어간 소스는 앞판만 벽 면에 남고 몸통은 벽 속으로 들어가며, 그 자리의 벽(겹이 여러 개여도)을 뚫는다.
  # 보관함 미리보기 그림: 모든 소스를 같은 각도로 — 소스의 정면에서, 살짝 위에서 내려다본 모습. 배경 없이.
  #   그 소스만 집 밖 먼 곳에 잠깐 복사해서 찍고 지운다. 보던 화면과 스타일은 그대로 되돌린다.
  #   tr = 그 소스가 놓인 자세, back = 벽 쪽(뒤) 방향 번호 (정면은 그 반대쪽)
  def self.thumb(model, defn, png, back = 0, tr = Geom::Transformation.new, below = false)
    view = model.active_view
    c0 = view.camera
    keep = [c0.eye, c0.target, c0.up, c0.perspective?, (c0.perspective? ? c0.fov : nil), (c0.perspective? ? nil : c0.height)]
    ro = model.rendering_options
    rk = {}
    %w[DrawHorizon DrawGround BackgroundColor].each { |k| rk[k] = (ro[k] rescue nil) }
    mm = 1.0 / 25.4
    bbm = model.bounds
    far = Geom::Point3d.new(bbm.max.x + 200_000.0 * mm, bbm.max.y + 200_000.0 * mm, bbm.max.z + 40_000.0 * mm)
    cp = nil
    begin
      mv = Geom::Transformation.translation(far - tr.origin)
      cp = model.entities.add_instance(defn, mv * tr)
      b = defn.bounds
      pts = (0..7).map { |k| mv * (tr * b.corner(k)) }
      c = Geom::Point3d.new(pts.sum(&:x) / 8.0, pts.sum(&:y) / 8.0, pts.sum(&:z) / 8.0)
      bx, by = Place::BACKS[back.to_i % 4]
      fl = Geom::Vector3d.new(-bx, -by, 0)
      wx = b.width.to_f; wy = b.height.to_f; wz = b.depth.to_f          # (스케치업의 width = x, height = y, depth = z)
      # 눕혀서 저장된 소스(벽에 붙는 넓은 면이 위를 보고 있는 것: 욕실장 · 샤워수전 등)는 그 넓은 면을 위에서 내려다본다
      lying = !below && (back.to_i >= 4 || (wz < wx && wz < wy && [wx, wy].max >= 900.0 * mm && defn.name.to_s !~ /욕조(?!\s*수전)/) || DabinLibrary.bar_lying?(wx, wy, wz))          # 천장에 다는 것(에어컨 등)은 눕힌 것으로 보지 않는다
      unless lying          # 욕조처럼 앞뒤로 긴 것은 좁은 끝이 아니라 긴 옆면이 보이게 옆에서 찍는다
        fl = Geom::Vector3d.new(-1, 0, 0) if fl.y.abs > 0.5 && wy > wx * 1.3
        fl = Geom::Vector3d.new(0, -1, 0) if fl.x.abs > 0.5 && wx > wy * 1.3
      end
      f = fl.transform(tr); f.z = 0
      f = Geom::Vector3d.new(0, -1, 0) if f.length < 1.0e-6
      f.normalize!
      el = (below ? -35.0 : (lying ? 62.0 : 35.0)) * Math::PI / 180.0          # 천장에 다는 것은 아래에서 올려다본다
      v = Geom::Vector3d.new(f.x * Math.cos(el), f.y * Math.cos(el), Math.sin(el))
      dg = [pts[0].distance(pts[7]).to_f, 30.0 * mm].max
      v.length = dg * 3.0
      eye = c.offset(v)
      d = c - eye; d.normalize!
      rt = d * Z_AXIS; rt.normalize!
      up = rt * d; up.normalize!
      th = 0.0; tv = 0.0
      pts.each do |q|
        w = q - eye; fz = w % d
        next if fz <= 1.0 * mm
        th = [th, ((w % rt) / fz).abs].max
        tv = [tv, ((w % up) / fz).abs].max
      end
      cam = Sketchup::Camera.new(eye, c, Z_AXIS)
      cam.perspective = true
      cam.fov = [[Math.atan([tv, th].max * 1.12) * 2.0 * 180.0 / Math::PI, 2.0].max, 60.0].min
      view.camera = cam
      ro['DrawHorizon'] = false if rk['DrawHorizon']
      ro['DrawGround'] = false if rk['DrawGround']
      ro['BackgroundColor'] = Sketchup::Color.new(255, 255, 255)
      view.write_image({ filename: png, width: 400, height: 400, antialias: true, transparent: true, compression: 0.9 })
    ensure
      cp.erase! if cp && cp.valid?
      rk.each { |k, val| (ro[k] = val unless val.nil? || ro[k] == val) rescue nil }
      e0, t0, u0, per, fov, hgt = keep
      bk = Sketchup::Camera.new(e0, t0, u0)
      bk.perspective = per
      per ? (bk.fov = fov if fov) : (bk.height = hgt if hgt)
      view.camera = bk
    end
    File.exist?(png)
  rescue StandardError => e
    log("미리보기 그림 오류: #{e.class}: #{e.message}")
    false
  end

  # 미리보기 그림이 아직 새 각도가 아닌 소스(표시가 없는 것)를 다시 찍는다 — 보관함 창을 열 때 몇 개씩.
  #   소스를 잠깐 불러와 찍고 바로 되돌리므로 열려 있는 모델에는 아무것도 남지 않는다.
  def self.fix_thumbs(model, max = 6)
    todo = Dir.glob(File.join(root, '*', '*.skp')).sort.select do |path|
      Place.memo(File.basename(File.dirname(path)), File.basename(path, '.skp'))['thumb'].to_i != 3
    end.first(max)
    return 0 if todo.empty?
    n = 0
    model.start_operation('소스 보관함 미리보기', false)
    begin
      todo.each do |path|
        tab = File.basename(File.dirname(path)); name = File.basename(path, '.skp')
        begin
          d = begin
            model.definitions.load(path, allow_newer: true)
          rescue ArgumentError
            model.definitions.load(path)
          end
          mm0 = Place.memo(tab, name)
          ok = d && thumb(model, d, File.join(root, tab, "#{name}.png"), (mm0['front'] || mm0['back']).to_i, Geom::Transformation.new, mm0['below'] ? true : false)
          # 못 찍은 것도 표시는 해 둔다 (창을 열 때마다 되풀이하지 않게)
          File.write(Place.side(tab, name), JSON.generate(mm0.merge('thumb' => 3)), encoding: 'UTF-8')
          n += 1 if ok
        rescue StandardError => e
          log("미리보기 다시 찍기 오류: #{tab}/#{name} #{e.class}: #{e.message}")
        end
      end
    ensure
      model.abort_operation
    end
    log("미리보기 다시 찍음: #{n}개")
    n
  rescue StandardError => e
    log("미리보기 다시 찍기 오류: #{e.class}: #{e.message}")
    0
  end

  # ---------------------------------------------------------------
  module Place
    MM = 1.0 / 25.4
    BACKS = [[0, 1], [1, 0], [0, -1], [-1, 0]].freeze      # 소스 기준으로 '벽 쪽(뒤)'이 되는 방향 후보

    def self.side(tab, name)
      File.join(DabinLibrary.root, tab, "#{name}.json")
    end

    def self.memo(tab, name)
      JSON.parse(File.read(side(tab, name), encoding: 'UTF-8'))
    rescue StandardError
      {}
    end

    def self.remember(tab, name, back)
      old = memo(tab, name)
      old.delete('thumb') if old['back'].to_i != back.to_i          # 벽 쪽이 바뀌면 정면도 바뀐다 → 미리보기 그림을 다시 찍게
      File.write(side(tab, name), JSON.generate(old.merge('back' => back)), encoding: 'UTF-8')
    rescue StandardError
      nil
    end

    # 소스의 꼭짓점들 (소스 기준 좌표)
    def self.points(defn, tr = Geom::Transformation.new, acc = [], depth = 0)
      defn.entities.each do |e|
        break if acc.size > 40_000
        if e.is_a?(Sketchup::Edge)
          acc << e.start.position.transform(tr) << e.end.position.transform(tr)
        elsif (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && depth < 6
          points(e.definition, tr * e.transformation, acc, depth + 1)
        end
      end
      acc
    end

    # 매립형 소스: 앞판(전체 크기의 판)과 몸통(그보다 작은 부분)을 가른다.
    # 돌려주는 값: { back: 뒤 방향 번호, embed: 벽 속으로 들어가는 깊이, box: 몸통 상자 [최소점, 최대점] } 또는 nil
    def self.recess(defn, plate_mm = nil)
      pts = points(defn)
      return nil if pts.size < 8
      b = defn.bounds
      lo = [b.min.x.to_f, b.min.y.to_f, b.min.z.to_f]; hi = [b.max.x.to_f, b.max.y.to_f, b.max.z.to_f]
      if plate_mm.is_a?(Numeric) && plate_mm > 0          # 소스 옆 메모(json)에 앞판 두께 'plate'(mm)가 적혀 있으면 그대로 쓴다 (앞판 뒤가 비스듬해 판을 못 찾는 스위치·콘센트 커버)
        edge = lo[1] + plate_mm * MM
        body = pts.select { |q| q.y.to_f > edge + 0.3 * MM }
        if body.size >= 4
          bo = body.map { |q| q.x.to_f }; bz = body.map { |q| q.z.to_f }
          return { back: 0, embed: hi[1] - edge, box: [[bo.min, edge, bz.min], [bo.max, hi[1], bz.max]], plate: plate_mm * MM }
        end
      end
      best = nil
      [0, 1].each do |a|                       # 앞뒤 축 후보: x 또는 y
        o = 1 - a
        len = hi[a] - lo[a]
        next if len < 10 * MM
        levels = Hash.new { |h, k| h[k] = [] }
        pts.each { |q| levels[(q.to_a[a].to_f / (0.5 * MM)).round] << q }
        full = levels.select do |_k, qs|
          os = qs.map { |q| q.to_a[o].to_f }; zs = qs.map { |q| q.z.to_f }
          os.max - os.min >= (hi[o] - lo[o]) * 0.97 && zs.max - zs.min >= (hi[2] - lo[2]) * 0.97
        end.keys.map { |k| k * 0.5 * MM }
        next if full.empty?
        near_lo = full.select { |v| v - lo[a] < len * 0.4 }; near_hi = full.select { |v| hi[a] - v < len * 0.4 }
        next unless near_lo.empty? != near_hi.empty?            # 한쪽 끝에만 판이 있어야 한다
        front_lo = !near_lo.empty?
        edge = front_lo ? near_lo.max : near_hi.min              # 판과 몸통의 경계
        body = pts.select { |q| front_lo ? q.to_a[a] > edge + 0.3 * MM : q.to_a[a] < edge - 0.3 * MM }
        next if body.size < 4
        embed = front_lo ? hi[a] - edge : edge - lo[a]
        plate = len - embed
        bo = body.map { |q| q.to_a[o].to_f }; bz = body.map { |q| q.z.to_f }
        mn = [0, 0, bz.min]; mx = [0, 0, bz.max]
        mn[o] = bo.min; mx[o] = bo.max
        mn[a] = front_lo ? edge : lo[a]; mx[a] = front_lo ? hi[a] : edge
        back = a == 1 ? (front_lo ? 0 : 2) : (front_lo ? 1 : 3)
        cand = { back: back, embed: embed, box: [mn, mx], plate: plate }
        best = cand if best.nil? || plate < best[:plate]
      end
      best
    rescue StandardError => e
      DabinLibrary.log("매립 분석 오류: #{e.class}: #{e.message}")
      nil
    end

    # 소스를 놓을 자리. p: 마우스가 가리킨 점, n: 벽 면이 방을 보는 방향(벽이 아니면 nil), back: 뒤 방향 번호, embed: 벽 속으로 들어갈 깊이
    # 닿은 면에 붙는 소스인가: :top = 천장에 다는 것(윗면이 붙는 면 — 다운라이트·환풍기 등), :back = 벽에 붙이는 것(뒷면이 붙는 면 — 수건걸이 등), nil = 세워 두는 것(가구·세면대·수전 등, 예전 방식)
    STICK_BACK = /걸이|벽등|월패드|콘센트|스위치|욕조수전|해바라기|거울|액자|시계|선반/.freeze unless defined?(STICK_BACK)
    def self.stick(tab, name)
      return :top if memo(tab, name)['below']
      return :corner if memo(tab, name)['corner']          # 벽 모서리(안쪽 코너)에 붙는 것 (코너선반)
      return :center if memo(tab, name)['center']          # 벽에 붙이되 마우스 자리가 소스의 가운데 (불빛이 번지는 거울처럼 테두리 밖으로 그림이 더 나간 것)
      return :back if tab.to_s =~ STICK_BACK
      nil
    end

    # 천장에 다는 소스(:top)에서 붙는 면(z = 0) 위로 올라온 몸통 → { embed: 면 속으로 들어가는 깊이, box: 몸통 상자 } (몸통이 없으면 nil = 뚫지 않는다)
    def self.top_rec(defn)
      # 소스넣기(조명 루비)가 만든 다운라이트·멀티 매입등·시스템에어컨은 그 루비가 천장 타공을 알아서 내고 메운다 → 여기서 또 뚫지 않는다
      return nil if defined?(::DabinLight) && %w[down multi ac].include?(defn.get_attribute('DabinLight', 'light').to_s)
      b = defn.bounds
      base = [[0.0, b.min.z.to_f].max, b.max.z.to_f].min
      return nil if b.max.z.to_f - base < 2.0 * MM
      pts = points(defn).select { |q| q.z.to_f > base + 0.5 * MM }
      return nil if pts.size < 3
      xs = pts.map { |q| q.x.to_f }; ys = pts.map { |q| q.y.to_f }
      return nil if xs.max - xs.min < 2.0 * MM || ys.max - ys.min < 2.0 * MM
      { back: 0, embed: b.max.z.to_f - base, box: [[xs.min, ys.min, base], [xs.max, ys.max, b.max.z.to_f]] }
    end

    # 천장에 다는 소스(:top)를 닿은 면(천장·벽·바닥 어디든)에 붙인다: 소스의 윗면(z = 0)이 그 면에 닿고, 마우스 자리가 소스의 가운데. Tab 으로 그 면 위에서 90도씩 돈다
    def self.frame_top(defn, p, n, back)
      b = defn.bounds
      into = Geom::Vector3d.new(-n.x, -n.y, -n.z); into.normalize!
      ref = into.z.abs < 0.7 ? Geom::Vector3d.new(0, 0, 1) : Geom::Vector3d.new(0, 1, 0)
      d = ref % into
      up = Geom::Vector3d.new(ref.x - into.x * d, ref.y - into.y * d, ref.z - into.z * d)
      up.normalize!
      o = Geom::Point3d.new(0, 0, 0)
      up = up.transform(Geom::Transformation.rotation(o, into, (back % 4) * Math::PI / 2.0)) if back % 4 != 0
      right = into.cross(up)
      lm = Geom::Vector3d.new(0, 0, 1); lu = Geom::Vector3d.new(0, 1, 0); lr = lm.cross(lu)
      rot = Geom::Transformation.axes(o, right, into, up) * Geom::Transformation.axes(o, lr, lm, lu).inverse
      cs = (0..7).map { |i| b.corner(i).transform(rot) }
      du = cs.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % right }
      dv = cs.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % up }
      base = [[0.0, b.min.z.to_f].max, b.max.z.to_f].min          # 붙는 면: 소스의 z = 0 (소스가 전부 그 위나 아래에 있으면 가까운 끝)
      pv = Geom::Vector3d.new(p.x, p.y, p.z)
      a = (pv % right) - (du.min + du.max) / 2.0; c = (pv % into) - base; e = (pv % up) - (dv.min + dv.max) / 2.0
      shift = Geom::Vector3d.new(right.x * a + into.x * c + up.x * e, right.y * a + into.y * c + up.y * e, right.z * a + into.z * c + up.z * e)
      tr = Geom::Transformation.translation(shift) * rot
      { tr: tr, into: into, right: right, up: up, corners: (0..7).map { |i| b.corner(i).transform(tr) }, center: true }
    end

    # 코너에 붙는 소스(코너선반): 벽에 대면 가장 가까운 안쪽 코너로 가서, 두 변이 두 벽을 따라 놓인다.
    # 소스는 모서리가 원점이고 두 변이 -x · -y 쪽으로 뻗게 만들어 둔 것 (좌우가 같은 모양).
    def self.frame_corner(defn, ip, n)
      f = ip.face
      return nil unless f && n
      tr = ip.transformation; p = ip.position
      into = Geom::Vector3d.new(-n.x, -n.y, 0)
      return nil unless into.length.to_f > 1.0e-9
      into.normalize!
      up = Geom::Vector3d.new(0, 0, 1); right = into.cross(up)
      out = into.reverse
      c = nil; along = nil
      # 방 안쪽(보는 쪽)으로 조금 나온 자리에서 벽을 따라 양옆으로 훑어, 가장 가까이에서 만나는 옆 벽을 찾는다 = 안쪽 코너.
      # 수전·호스 같은 작은 것은 벽으로 치지 않는다. 코너 선을 바로 찍어도 된다.
      eye = Sketchup.active_model.active_view.camera.eye
      e = Geom::Vector3d.new(eye.x - p.x, eye.y - p.y, 0)
      e = out.clone unless e.length.to_f > 1.0e-9
      e.normalize!
      q = p.offset(e, 30.mm)
      dn = (q - p) % out
      (q = p.offset(out, 30.mm); dn = 30.mm.to_f) if dn < 5.mm
      foot = q.offset(out, -dn)          # q 를 찍은 벽 면에 내린 자리
      best = nil
      [right, right.reverse].each do |dir|
        from = q
        8.times do
          h = Sketchup.active_model.raytest([from, dir], true)
          break unless h
          hp, path = h
          fc = path.last
          ok = false; m = nil
          if fc.is_a?(Sketchup::Face)
            t = Geom::Transformation.new
            path[0...-1].each { |x| t = t * x.transformation if x.respond_to?(:transformation) }
            m = fc.normal.transform(t)
            m.normalize! if m.length.to_f > 1.0e-9
            bb = fc.bounds
            ok = m.z.abs < 0.3 && (m % dir).abs > 0.5 && bb.diagonal > 120.mm          # 세로로 서 있고, 마주 보고, 어느 정도 큰 면 = 벽
          end
          if ok
            m.reverse! if m % dir > 0
            sdist = ((hp - foot) % m) / (dir % m)          # 찍은 벽 면 위에서 옆 벽 면까지
            best = [sdist.abs, foot.offset(dir, sdist), dir] if best.nil? || sdist.abs < best[0]
            break
          end
          from = hp.offset(dir, 1.mm)          # 벽이 아닌 것은 지나쳐서 계속 본다
        end
      end
      if best
        c = Geom::Point3d.new(best[1].x, best[1].y, p.z); along = best[2].reverse
      end
      unless c          # 옆 벽을 못 찾으면 그 벽 면의 가장 가까운 세로 모서리로
        best = nil
        f.outer_loop.edges.each do |e|
          a = e.start.position.transform(tr); b = e.end.position.transform(tr)
          v = b - a
          next unless v.length.to_f > 1.0e-6 && (v.z.to_f / v.length.to_f).abs > 0.95
          d = Geom::Vector3d.new(a.x - p.x, a.y - p.y, 0) % right
          best = [d.abs, d, a] if best.nil? || d.abs < best[0]
        end
        return nil unless best
        c = Geom::Point3d.new(best[2].x, best[2].y, p.z)
        along = best[1] > 0 ? right.reverse : right          # 모서리에서 마우스가 있는 쪽으로
      end
      a1, a2 = (along.cross(out) % up) > 0 ? [along, out] : [out, along]
      t = Geom::Transformation.axes(c, a1.reverse, a2.reverse, up)
      b = defn.bounds
      { tr: t, corner: true, into: into, right: right, up: up, corners: (0..7).map { |i| b.corner(i).transform(t) } }
    end

    def self.frame(defn, p, n, back, embed, rec = nil, ceil = false, stick = nil)
      b = defn.bounds
      return frame_top(defn, p, n, back) if n && stick == :top
      return frame_flat(defn, p, n, back, embed, rec) if n && rec && n.z.abs >= 0.3
      # 벽에 붙이는 소스(:back)를 바닥·천장 같은 면에 대면: 뒷면이 그 면에 붙는다 (세워서 저장된 것만 — 눕혀 저장된 것은 원래 바닥에 놓인 모양 그대로)
      return frame_flat(defn, p, n, back, 0.0, { back: back % 4 }) if n && !rec && (stick == :back || stick == :center) && n.z.abs >= 0.3 && back % 8 < 4
      up = Geom::Vector3d.new(0, 0, 1)
      if n
        into = Geom::Vector3d.new(-n.x, -n.y, 0); into.normalize!
      else
        into = Geom::Vector3d.new(0, 1, 0)
      end
      right = into.cross(up)                                   # 앞에서 벽을 볼 때 오른쪽
      if back % 8 < 4
        # 세워서 저장된 소스: 위는 그대로 두고 수직축으로만 돌려 '뒤'를 벽 쪽으로
        bl = BACKS[back % 4]
        ang = Math.atan2(into.y, into.x) - Math.atan2(bl[1], bl[0])
        rot = Geom::Transformation.rotation(Geom::Point3d.new(0, 0, 0), up, ang)
      else
        # 눕혀서 저장된 소스(벽에 붙는 면이 바닥을 보고 저장된 것): 소스의 위쪽(z)이 벽에서 방 쪽으로 나오게 세운다
        ax = [[right, up], [up, right.reverse], [right.reverse, up.reverse], [up.reverse, right]][back % 4]
        rot = Geom::Transformation.axes(Geom::Point3d.new(0, 0, 0), ax[0], ax[1], into.reverse)
      end
      cs = (0..7).map { |i| b.corner(i).transform(rot) }
      du = cs.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % right }
      di = cs.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % into }
      dz = cs.map { |q| q.z.to_f }
      pu = Geom::Vector3d.new(p.x, p.y, p.z) % right; pi = Geom::Vector3d.new(p.x, p.y, p.z) % into
      ctr = n && stick == :center
      shift = Geom::Vector3d.linear_combination(pu - (ctr ? (du.min + du.max) / 2.0 : du.min), right, pi - (di.max - embed), into)
      # 높이: 보통은 소스의 맨 아래를 가리킨 점에 맞춘다.
      # 천장 면에 댔을 때는 소스를 만들 때 잡아 둔 기준면(z = 0)을 천장 면에 맞춘다: 환풍기처럼 천장 아래로 내려오는 것은 내려오고, 다운라이트처럼 속으로 들어가는 것은 들어간다.
      base = dz.min
      base = [[0.0, dz.min].max, dz.max].min if ceil && !n && back % 8 < 4
      base = (dz.min + dz.max) / 2.0 if ctr
      shift = shift + Geom::Vector3d.new(0, 0, p.z.to_f - base)
      tr = Geom::Transformation.translation(shift) * rot
      { tr: tr, into: into, right: right, up: up, corners: (0..7).map { |i| b.corner(i).transform(tr) } }
    end

    # 매립형 소스가 벽이 아닌 면(상판·바닥·천장·기운 면)에 닿았을 때: 앞판이 그 면에 붙고 몸통은 면 속으로 들어간다.
    # Tab 을 누르면 그 면 위에서 90도씩 돈다.
    def self.frame_flat(defn, p, n, back, embed, rec)
      b = defn.bounds
      into = Geom::Vector3d.new(-n.x, -n.y, -n.z); into.normalize!
      hz = [[0, 1, 0], [1, 0, 0], [0, -1, 0], [-1, 0, 0]][(back - rec[:back]) % 4]
      up = Geom::Vector3d.new(hz[0], hz[1], hz[2])
      d = up % into
      up = Geom::Vector3d.new(up.x - into.x * d, up.y - into.y * d, up.z - into.z * d)      # 면 위에 눕힌 '위' 방향
      up = Geom::Vector3d.new(0, 0, 1) if up.length.to_f < 1.0e-6
      up.normalize!
      right = into.cross(up)
      bl = BACKS[rec[:back] % 4]
      lb = Geom::Vector3d.new(bl[0], bl[1], 0); lu = Geom::Vector3d.new(0, 0, 1); lr = lb.cross(lu)
      o = Geom::Point3d.new(0, 0, 0)
      rot = Geom::Transformation.axes(o, right, into, up) * Geom::Transformation.axes(o, lr, lb, lu).inverse
      cs = (0..7).map { |i| b.corner(i).transform(rot) }
      du = cs.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % right }
      di = cs.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % into }
      dv = cs.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % up }
      pv = Geom::Vector3d.new(p.x, p.y, p.z)
      a = (pv % right) - du.min; c = (pv % into) - (di.max - embed); e = (pv % up) - dv.min
      shift = Geom::Vector3d.new(right.x * a + into.x * c + up.x * e, right.y * a + into.y * c + up.y * e, right.z * a + into.z * c + up.z * e)
      tr = Geom::Transformation.translation(shift) * rot
      { tr: tr, into: into, right: right, up: up, corners: (0..7).map { |i| b.corner(i).transform(tr) } }
    end

    # 쏘아 보기 (방금 넣은 소스는 건너뛴다)
    def self.ray(model, org, dir, skip)
      o = org
      12.times do
        r = model.raytest([o, dir])
        return nil unless r
        return r unless (r[1] || []).include?(skip)
        o = r[0].offset(dir, 0.2 * MM)
      end
      nil
    end

    # 뚫기: rect = 닿은 면 위의 몸통 자리 네 꼭짓점(월드), into = 면 속 방향, depth = 들어가는 깊이, skip = 방금 넣은 소스
    # 몸통 자리 여러 군데에서 속으로 쏘아 보아, 그 깊이 안에 걸리는 겹(상판·윗판·보강목·타일 …)을 그룹이 몇 개든, 몸통 자리의 일부만 덮고 있어도 모두 뚫는다.
    # 돌려주는 값: 뚫은 겹 수
    def self.cut(model, rect, into, depth, skip, recs = nil)
      e1 = rect[1] - rect[0]; e2 = rect[3] - rect[0]
      samples = []
      [0.5, 0.1, 0.9, 0.3, 0.7].each { |a| [0.5, 0.12, 0.88].each { |c| samples << rect[0].offset(e1, e1.length * a).offset(e2, e2.length * c) } }
      bad = []
      done = 0
      60.times do
        target = nil
        samples.each do |s|
          o = s.offset(into, -2.0 * MM)
          12.times do
            r = ray(model, o, into, skip)
            break unless r
            dist = (r[0] - s) % into
            break if dist > depth - 0.5 * MM
            f = r[1].last
            if !f.is_a?(Sketchup::Face) || bad.include?(f)
              o = r[0].offset(into, 0.2 * MM)                    # 못 뚫는 면은 지나쳐서 그 뒤를 본다
              next
            end
            target = [r, dist]
            break
          end
          break if target
        end
        break unless target
        res = cut_layer(model, rect, into, depth, target[0], target[1], recs)
        if res == :retry
          next
        elsif res
          done += 1
        else
          f = target[0][1].last
          bad << f if f.valid?
        end
      end
      done
    end

    # 한 겹 뚫기. 돌려주는 값: true(뚫음) / false(못 뚫음) / :retry(같은 것이 여러 곳에 복사돼 있어 따로 떼었으니 다시)
    def self.cut_layer(model, rect, into, depth, hit, dist, recs = nil)
      path = hit[1]
      face = path.last
      boxes = path[0...-1]
      shared = boxes.select { |e| e.respond_to?(:make_unique) && e.definition.count_instances > 1 }
      unless shared.empty?
        shared.each(&:make_unique)            # 같은 것이 다른 곳에도 복사돼 있으면 이것만 따로 떼어 뚫는다
        return :retry
      end
      tr = Geom::Transformation.new
      boxes.each { |e| tr *= e.transformation }
      inv = tr.inverse
      ents = boxes.empty? ? model.entities : boxes.last.definition.entities
      nw = face.normal.transform(tr)
      return false if (nw % into).abs < 0.98 * nw.length.to_f      # 닿은 면과 나란하지 않은 면은 건드리지 않는다
      plane = face.plane
      fnorm = face.normal
      loc = rect.map { |q| q.offset(into, dist).transform(inv).project_to_plane(plane) }
      linto = into.transform(inv); linto.normalize!
      a1 = loc[1] - loc[0]; a2 = loc[3] - loc[0]
      l1 = a1.length.to_f; l2 = a2.length.to_f
      return false if l1 < 1.0e-6 || l2 < 1.0e-6
      uv = lambda { |q| v = q - loc[0]; Geom::Point3d.new((v % a1) / l1, (v % a2) / l2, 0) }      # 몸통 자리 기준 평면 좌표
      on = lambda { |g| g.normal.parallel?(fnorm) && g.vertices[0].position.distance_to_plane(plane) < 0.05 * MM }
      # 이 평면에 원래 있던 면들의 윤곽(구멍 포함): 몸통 자리 가운데 어디가 실제로 재료가 있는 곳인지 가리는 데 쓴다
      olds = ents.grep(Sketchup::Face).select { |g| on.call(g) }.map do |g|
        [g.outer_loop.vertices.map { |v| uv.call(v.position) }, g.loops.reject(&:outer?).map { |l| l.vertices.map { |v| uv.call(v.position) } }]
      end
      before = {}
      ents.grep(Sketchup::Edge).each { |e| before[e] = true }
      # 몸통 자리 네 변이 이 평면의 기존 선과 만나는 곳을 찾는다 (판 가장자리가 몸통 자리를 가로지르는 경우)
      n1 = a1.clone; n1.normalize!
      n2 = a2.clone; n2.normalize!
      eps = 0.01 * MM
      segs = ents.grep(Sketchup::Edge).select { |e| e.vertices.all? { |v| v.position.distance_to_plane(plane) < 0.05 * MM } }.map { |e| [uv.call(e.start.position), uv.call(e.end.position)] }
      sides = [[[0.0, 0.0], [l1, 0.0]], [[l1, 0.0], [l1, l2]], [[l1, l2], [0.0, l2]], [[0.0, l2], [0.0, 0.0]]]
      cuts = sides.map do |pa, pb|
        rx = pb[0] - pa[0]; ry = pb[1] - pa[1]; len = Math.sqrt(rx * rx + ry * ry)
        ts = [0.0, 1.0]
        segs.each do |c, d|
          sx = d.x - c.x; sy = d.y - c.y
          qx = c.x - pa[0]; qy = c.y - pa[1]
          den = rx * sy - ry * sx
          if den.abs < 1.0e-9 * [len * Math.sqrt(sx * sx + sy * sy), 1.0e-12].max
            next if (qx * ry - qy * rx).abs > eps * len            # 나란하지만 떨어져 있음
            [c, d].each { |pt| t = ((pt.x - pa[0]) * rx + (pt.y - pa[1]) * ry) / (len * len); ts << t if t > 0 && t < 1 }
          else
            t = (qx * sy - qy * sx) / den
            u = (qx * ry - qy * rx) / den
            el = Math.sqrt(sx * sx + sy * sy)
            ts << t if t > 0 && t < 1 && u > -eps / el && u < 1 + eps / el
          end
        end
        ts = ts.sort
        ts = ts.each_with_index.reject { |t, i| i > 0 && (t - ts[i - 1]) * len < eps }.map(&:first)
        [pa, pb, ts]
      end
      if cuts.all? { |c| c[2].size == 2 }
        ents.add_face(loc)                       # 기존 선과 만나지 않음: 몸통 자리가 한 면 안에 통째로 들어 있다
      else
        in_mat = lambda do |x, y|
          q2 = Geom::Point3d.new(x, y, 0)
          olds.any? { |outer, holes| Geom.point_in_polygon_2D(q2, outer, true) && holes.none? { |h| Geom.point_in_polygon_2D(q2, h, false) } }
        end
        p3 = lambda { |x, y| loc[0].offset(n1, x).offset(n2, y) }
        added = []
        cuts.each do |pa, pb, ts|
          ts.each_cons(2) do |t0, t1|
            x0 = pa[0] + (pb[0] - pa[0]) * t0; y0 = pa[1] + (pb[1] - pa[1]) * t0
            x1 = pa[0] + (pb[0] - pa[0]) * t1; y1 = pa[1] + (pb[1] - pa[1]) * t1
            next unless in_mat.call((x0 + x1) / 2.0, (y0 + y1) / 2.0)      # 재료가 있는 곳에만 선을 긋는다
            e = ents.add_line(p3.call(x0, y0), p3.call(x1, y1))
            added << e if e
          end
        end
        added.each { |e| e.find_faces if e.valid? && e.faces.size < 2 }
      end
      tol = 0.05 * MM
      inside = lambda do |g|
        g.vertices.all? { |v| p2 = uv.call(v.position); p2.x > -tol && p2.x < l1 + tol && p2.y > -tol && p2.y < l2 + tol }
      end
      pieces = ents.grep(Sketchup::Face).select { |g| on.call(g) && inside.call(g) }
      rem = depth - dist
      did = false
      pieces.each do |pc|
        next unless pc.valid?
        tri = pc.mesh.polygon_points_at(1)
        next unless tri && tri.length >= 3
        q = Geom::Point3d.new((tri[0].x + tri[1].x + tri[2].x) / 3.0, (tri[0].y + tri[1].y + tri[2].y) / 3.0, (tri[0].z + tri[1].z + tri[2].z) / 3.0)      # 이 조각 안의 한 점
        q2 = uv.call(q)
        solid = olds.any? { |outer, holes| Geom.point_in_polygon_2D(q2, outer, true) && holes.none? { |h| Geom.point_in_polygon_2D(q2, h, false) } }
        unless solid
          pc.erase!                              # 재료가 없는 허공에 생긴 조각은 지운다
          next
        end
        # 이 겹의 두께: 같은 덩어리 안에서, 이 조각 뒤쪽에 나란히 있고 이 점을 덮는 면까지의 거리
        thick = nil
        ents.grep(Sketchup::Face).each do |g|
          next if g == pc || !g.normal.parallel?(fnorm)
          p3 = q.project_to_plane(g.plane)
          t = (p3 - q) % linto
          next if t < 0.3 * MM || t > 800 * MM || (thick && t >= thick)
          next if [Sketchup::Face::PointOutside, Sketchup::Face::PointNotOnPlane].include?(g.classify_point(p3))
          thick = t
        end
        # 나중에 소스를 지우면 이 구멍을 도로 메울 수 있게, 뚫기 전 모습을 적어 둔다
        vs = pc.outer_loop.vertices
        mat = pc.material; bmat = pc.back_material
        memo = { 'c' => (boxes.empty? ? 0 : boxes.last.persistent_id), 'o' => loc[0].to_a, 'u' => n1.to_a, 'v' => n2.to_a, 'w' => linto.to_a,
                 'p' => vs.map { |v| d0 = v.position - loc[0]; [d0 % n1, d0 % n2] }, 'd' => 0.0, 'thru' => false, 'flip' => (pc.normal % linto > 0),
                 'm' => (mat ? mat.name : nil), 'bm' => (bmat ? bmat.name : nil) }
        # 조각의 변 가운데 판의 바깥 가장자리에 걸친 것(그 옆면도 같이 뚫려 나가는 변)
        memo['s'] = (0...vs.size).select do |i|
          e = vs[i].common_edge(vs[(i + 1) % vs.size])
          e && e.faces.any? { |g| g != pc && !g.normal.parallel?(fnorm) }
        end
        if thick
          cutd = [rem, thick].min
          memo['d'] = cutd; memo['thru'] = (cutd >= thick - 0.05 * MM)
          pc.pushpull(pc.normal % linto > 0 ? cutd : -cutd)
        else
          pc.erase!                              # 두께 없는 한 장짜리 면: 구멍만 낸다
        end
        recs << memo if recs
        did = true
      end
      # 몸통 자리 선 가운데 허공에 남은 것(면이 하나도 안 붙은 새 선)을 지운다
      ents.grep(Sketchup::Edge).each { |e| e.erase! if e.valid? && !before[e] && e.faces.empty? }
      did
    rescue StandardError => e
      DabinLibrary.log("뚫기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
      false
    end

    # 매립 소스를 지우면 그 소스가 뚫었던 구멍을 도로 메운다.
    # 뚫을 때 적어 둔 기록은 모델 안에 들어 있어서(파일을 닫았다 열어도, 되돌리기를 해도 같이 따라감), 소스가 없어진 것을 알아채면 그 기록대로 메운다.
    module Holes
      NAME = 'DabinLibraryHoles'
      MM = 1.0 / 25.4

      class ModelObs < Sketchup::ModelObserver
        def onTransactionCommit(model)
          Holes.soon(model)
        end
      end

      class AppObs < Sketchup::AppObserver
        def onNewModel(model)
          Holes.watch(model)
        end

        def onOpenModel(model)
          Holes.watch(model)
        end
      end

      def self.boot
        @mobs ||= ModelObs.new
        unless @aobs
          @aobs = AppObs.new
          Sketchup.add_observer(@aobs)
        end
        watch(Sketchup.active_model)
      end

      def self.watch(model)
        return unless model
        @mobs ||= ModelObs.new
        model.remove_observer(@mobs)
        model.add_observer(@mobs)
      end

      # meta = 옮겼을 때 구멍을 다시 낼 수 있게 적어 두는 것 (넣은 자리 't', 몸통 자리 네모 'rect', 면 속 방향 'into', 깊이 'e')
      def self.save(model, inst, recs, meta = nil)
        return if !inst || !inst.valid?
        return if (recs.nil? || recs.empty?) && meta.nil?
        model.set_attribute(NAME, inst.persistent_id.to_s, JSON.generate(meta ? meta.merge('r' => recs || []) : recs))
      end

      def self.moved?(e, val)
        return false unless val.is_a?(Hash) && val['t'].is_a?(Array) && val['t'].size == 16 && e.parent.is_a?(Sketchup::Model)
        a = e.transformation.to_a
        (0...16).any? { |i| (a[i] - val['t'][i].to_f).abs > 1.0e-6 }
      end

      # 작업 하나가 끝날 때마다 불린다. 적어 둔 구멍이 없으면 아무 일도 하지 않는다.
      def self.soon(model)
        return if @busy || @wait
        d = model.attribute_dictionary(NAME)
        return if d.nil? || d.length.zero?
        @wait = true
        UI.start_timer(0, false) do
          @wait = false
          check(model)
        end
      end

      def self.check(model)
        return 0 if @busy || !model || !model.valid?
        d = model.attribute_dictionary(NAME)
        return 0 if d.nil? || d.length.zero?
        gone = []; moved = []
        d.keys.each do |k|
          e = model.find_entity_by_persistent_id(k.to_i)
          if e.nil? || !e.valid? || e.deleted?
            gone << k
          elsif d[k].to_s.start_with?('{') && moved?(e, (JSON.parse(d[k]) rescue nil))
            moved << [k, e]
          end
        end
        return 0 if gone.empty? && moved.empty?
        @busy = true
        n = 0
        model.start_operation(moved.empty? ? '매립 구멍 메우기' : '매립 구멍 옮기기', true, false, true)      # 방금 한 지우기·옮기기와 한 묶음: 되돌리기 한 번에 소스와 구멍이 같이 돌아온다
        gone.each do |k|
          val = (JSON.parse(d[k]) rescue [])
          recs = val.is_a?(Hash) ? (val['r'] || []) : val
          recs.reverse_each { |r| n += 1 if fill(model, r) }
          d.delete_key(k)
        end
        cutn = 0
        moved.each do |k, e|          # 옮긴 소스: 옛 구멍을 메우고 새 자리에 다시 뚫는다
          val = JSON.parse(d[k])
          (val['r'] || []).reverse_each { |r| n += 1 if fill(model, r) }
          delta = e.transformation * Geom::Transformation.new(val['t'].map(&:to_f)).inverse
          rect = val['rect'].map { |q| Geom::Point3d.new(q.map(&:to_f)).transform(delta) }
          into = Geom::Vector3d.new(val['into'].map(&:to_f)).transform(delta); into.normalize!
          recs = []
          cutn += Place.cut(model, rect, into, val['e'].to_f, e, recs)
          d[k] = JSON.generate(val.merge('r' => recs, 't' => e.transformation.to_a, 'rect' => rect.map(&:to_a), 'into' => into.to_a))
        end
        model.commit_operation
        DabinLibrary.log("매립 소스 #{gone.size}개가 지워져 구멍 #{n}곳을 메움") unless gone.empty?
        DabinLibrary.log("매립 소스 #{moved.size}개를 옮겨 구멍을 다시 냄 (메움 #{n} · 뚫음 #{cutn})") unless moved.empty?
        n
      rescue StandardError => e
        (model.abort_operation rescue nil)
        DabinLibrary.log("구멍 메우기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        0
      ensure
        @busy = false
      end

      # 구멍 하나 메우기: 뚫을 때 없어진 겉면(윗면·뚫고 나간 아랫면·판 가장자리 옆면)을 다시 만들고, 구멍 안쪽 벽과 바닥, 남는 선을 없앤다.
      def self.fill(model, r)
        if r['c'].to_i.zero?
          ents = model.entities
        else
          g = model.find_entity_by_persistent_id(r['c'].to_i)
          return false unless g && g.valid? && g.respond_to?(:definition)
          ents = g.definition.entities
        end
        o = Geom::Point3d.new(r['o']); u = Geom::Vector3d.new(r['u']); v = Geom::Vector3d.new(r['v']); w = Geom::Vector3d.new(r['w'])
        poly = r['p']; d = r['d'].to_f
        return false if poly.size < 3
        tol = 0.05 * MM
        pt = lambda { |xy, t| Geom::Point3d.new(o.x + u.x * xy[0] + v.x * xy[1] + w.x * t, o.y + u.y * xy[0] + v.y * xy[1] + w.y * t, o.z + u.z * xy[0] + v.z * xy[1] + w.z * t) }
        p2 = poly.map { |x, y| Geom::Point3d.new(x, y, 0) }
        near = lambda do |x, y|          # 조각 테두리 선에 붙어 있는가
          (0...poly.size).any? do |i|
            ax, ay = poly[i]; bx, by = poly[(i + 1) % poly.size]
            dx = bx - ax; dy = by - ay; l2 = dx * dx + dy * dy
            t = l2 < 1.0e-12 ? 0.0 : [[((x - ax) * dx + (y - ay) * dy) / l2, 0.0].max, 1.0].min
            Math.hypot(x - ax - dx * t, y - ay - dy * t) < tol
          end
        end
        inside = lambda do |q|           # 뚫었던 자리(기둥 모양) 안이나 그 겉에 있는 점인가
          dq = q - o
          t = dq % w
          next false if t < -tol || t > d + tol
          x = dq % u; y = dq % v
          near.call(x, y) || Geom.point_in_polygon_2D(Geom::Point3d.new(x, y, 0), p2, true)
        end
        # 조각 안의 한 점: 거기 윗면이 이미 있으면 구멍이 없는 것이니 손대지 않는다
        c = nil
        (0...poly.size).each do |i|
          a = poly[i]; b = poly[(i + 1) % poly.size]; e = poly[(i + 2) % poly.size]
          m = [(a[0] + b[0] + e[0]) / 3.0, (a[1] + b[1] + e[1]) / 3.0]
          if Geom.point_in_polygon_2D(Geom::Point3d.new(m[0], m[1], 0), p2, false)
            c = m
            break
          end
        end
        return false unless c
        ctop = pt.call(c, 0.0)
        out = [Sketchup::Face::PointOutside, Sketchup::Face::PointNotOnPlane]
        return false if ents.grep(Sketchup::Face).any? { |f| f.normal.parallel?(w) && !out.include?(f.classify_point(ctop)) }
        # 구멍 안쪽 벽과 바닥
        ents.grep(Sketchup::Face).select { |f| f.vertices.all? { |x| inside.call(x.position) } }.each { |f| f.erase! if f.valid? }
        mats = model.materials
        dress = lambda do |f, want|      # 새로 만든 면을 이웃한 같은 평면의 면과 같은 방향·같은 재질로 맞춘다
          nb = nil
          f.edges.each { |e| e.faces.each { |g2| nb ||= g2 if g2 != f && g2.normal.parallel?(f.normal) } }
          if nb
            f.reverse! if nb.normal % f.normal < 0
            f.material = nb.material; f.back_material = nb.back_material
          else
            f.reverse! if want && f.normal % want < 0
            f.material = mats[r['m']] if r['m'] && mats[r['m']]
            f.back_material = mats[r['bm']] if r['bm'] && mats[r['bm']]
          end
        end
        # 벽이 없어져 면 없이 남은 선(구멍 속 세로 선·바닥 선)
        ents.grep(Sketchup::Edge).each { |e| e.erase! if e.valid? && e.faces.empty? && inside.call(e.start.position) && inside.call(e.end.position) }
        covered = lambda { |t| q = pt.call(c, t); ents.grep(Sketchup::Face).any? { |f| f.normal.parallel?(w) && !out.include?(f.classify_point(q)) } }
        close = lambda do |t, want|      # 깊이 t 에 있던 겉면을 되살린다
          # 면 한가운데 난 구멍이면 구멍 테두리 선을 한꺼번에 지워서 원래 면으로 되돌린다
          rim = ents.grep(Sketchup::Edge).select do |e|
            [e.start.position, e.end.position].all? { |q| dq = q - o; ((dq % w) - t).abs < tol && near.call(dq % u, dq % v) }
          end
          ents.erase_entities(rim) if !rim.empty? && rim.all? { |e| fs = e.faces; fs.size == 1 && fs[0].normal.parallel?(w) && !fs[0].outer_loop.edges.include?(e) }
          next if covered.call(t)
          # 판 가장자리에 걸친 구멍이면 면을 새로 만들어 막는다
          f = ents.add_face(poly.map { |xy| pt.call(xy, t) })
          dress.call(f, want) if f
        end
        close.call(0.0, w.reverse)
        if d > tol
          close.call(d, w) if r['thru']
          (r['s'] || []).each do |i|
            a = poly[i]; b = poly[(i + 1) % poly.size]
            sf = ents.add_face(pt.call(a, 0.0), pt.call(b, 0.0), pt.call(b, d), pt.call(a, d))
            dress.call(sf, nil) if sf
          end
        end
        # 남는 선: 같은 평면의 면 둘 사이에 낀 선과, 면이 하나도 안 붙은 선
        3.times do
          ents.grep(Sketchup::Edge).each do |e|
            next unless e.valid? && inside.call(e.start.position) && inside.call(e.end.position)
            fs = e.faces
            if fs.empty?
              e.erase!
            elsif fs.size == 2 && fs[0].normal.parallel?(fs[1].normal) && fs[0].material == fs[1].material
              e.erase!
            end
          end
        end
        ok = covered.call(0.0)
        DabinLibrary.log('구멍 메우기: 윗면이 다시 생기지 않음') unless ok
        ok
      end
    end

    # 실제로 넣기. 돌려주는 값: [넣은 소스, 뚫은 겹 수]
    def self.put(model, defn, p, n, back, rec, ceil = false, stick = nil)
      rec = top_rec(defn) if n && stick == :top          # 천장에 다는 소스: 면 위로 올라온 몸통이 있으면 그 자리를 뚫는다 (지우면 다시 메워진다)
      embed = (n && rec) ? rec[:embed] : 0.0
      fr = frame(defn, p, n, back, embed, rec, ceil, stick)
      inst = model.active_entities.add_instance(defn, model.edit_transform.inverse * fr[:tr])
      holes = 0
      if n && rec
        mn, mx = rec[:box]
        # 몸통 상자의 여덟 꼭짓점을 놓인 자리로 옮겨, 벽 면(판 뒷면) 위의 네모로 만든다
        cs = [0, 1].product([0, 1], [0, 1]).map { |i, j, k| Geom::Point3d.new(i.zero? ? mn[0] : mx[0], j.zero? ? mn[1] : mx[1], k.zero? ? mn[2] : mx[2]).transform(fr[:tr]) }
        us = cs.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % fr[:right] }; zs = cs.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % fr[:up] }
        wall = Geom::Vector3d.new(p.x, p.y, p.z) % fr[:into]
        mk = lambda do |u, z|          # 닿은 면 위의 점: 오른쪽 u, 위 z (벽이면 위 = 높이, 상판이면 면 위의 한 방향)
          r = fr[:right]; w = fr[:up]; i = fr[:into]
          Geom::Point3d.new(r.x * u + w.x * z + i.x * wall, r.y * u + w.y * z + i.y * wall, r.z * u + w.z * z + i.z * wall)
        end
        rect = [mk.call(us.min, zs.min), mk.call(us.max, zs.min), mk.call(us.max, zs.max), mk.call(us.min, zs.max)]
        recs = []
        holes = cut(model, rect, fr[:into], embed, inst, recs)
        meta = inst.parent.is_a?(Sketchup::Model) ? { 't' => inst.transformation.to_a, 'rect' => rect.map(&:to_a), 'into' => fr[:into].to_a, 'e' => embed } : nil
        Holes.save(model, inst, recs, meta)
      end
      [inst, holes]
    end

    # 욕실장을 젠다이에 맞춰 넣기.
    #   젠다이(타일 루비가 만든 것) 위쪽 벽에 마우스를 올리면: 쓸 수 있는 길이에서 양쪽 30씩(모두 60) 뺀 길이로 욕실장을 맞춘다.
    #   쓸 수 있는 길이 = 젠다이 길이. 롱젠다이는 샤워공간(750, 바닥까지 내려오는 쪽)을 뺀다.
    #   길이가 늘고 주는 것: 플랩장(통째로) · 복합 플랩장(거울 문 쪽만) · 슬라이드장(문 두 짝이 똑같이). 나머지 욕실장은 젠다이에 맞추지 않는다 (마우스 자리에 원래 길이 그대로)
    module Fit
      JD = 'DABIN_Jendai_v1' unless defined?(JD)
      SIDE = 30.0 unless defined?(SIDE)            # 욕실장 양옆에 남기는 틈 (mm)
      SHOWER = 750.0 unless defined?(SHOWER)       # 롱젠다이에서 빼는 샤워공간 (mm)
      # 소스의 가로(x, mm) 어디부터 얼마만큼 따라 움직이는가: [[이 자리부터, 늘어난 길이의 몇 배만큼 옮김], …]
      CUTS = {
        '플랩장'      => [[600.0, 1.0]],                 # 가운데에서 갈라 오른쪽이 따라간다 = 통째로 늘어난다
        '복합 플랩장' => [[972.0, 1.0]],                 # 왼쪽 칸(445)은 그대로, 오른쪽 거울 문만 늘어난다
        '슬라이드장'  => [[300.0, 0.5], [900.0, 1.0]]    # 문 두 짝이 절반씩 늘어난다 (가운데 부속은 절반만큼, 오른쪽 끝 부속은 전부 옮김)
      }.freeze unless defined?(CUTS)
      SHORTEST = { '플랩장' => 300.0, '복합 플랩장' => 750.0, '슬라이드장' => 600.0 }.freeze unless defined?(SHORTEST)

      def self.cabinet?(tab)
        tab.to_s.include?('욕실장')
      end

      # 모델 안의 젠다이들 → [[묶음, 모델 좌표로 가는 변환], …]
      def self.jendais(model)
        out = []
        walk = lambda do |ents, tr, depth|
          ents.grep(Sketchup::Group).each do |g|
            next unless g.valid? && !g.hidden? && g.layer.visible?
            t = tr * g.transformation
            out << [g, t] if g.get_attribute(JD, 'dims')
            walk.call(g.entities, t, depth + 1) if depth < 2
          end
        end
        walk.call(model.entities, Geom::Transformation.new, 0)
        out
      end

      # 벽 위의 점 p (방 쪽을 보는 면 방향 n) 아래에 젠다이가 있으면 → 쓸 수 있는 구간의 양 끝 (모델 좌표) 과 정보
      def self.find(model, p, n)
        best = nil
        jendais(model).each do |g, t|
          d = g.get_attribute(JD, 'dims')
          next unless d.is_a?(Array) && d.size >= 6
          len = d[0].to_f; hgt = d[1].to_f
          u = t.xaxis; out = t.yaxis
          next if u.length.to_f < 1.0e-9 || out.length.to_f < 1.0e-9
          u.normalize!; out.normalize!
          next if (n % out).abs < 0.95
          s = t.origin
          v = p - s
          along = v % u; dist = v % out
          next if along < -1.0 * MM || along > len + 1.0 * MM
          next if dist.abs > 30.0 * MM                       # 젠다이가 붙은 그 벽 면 위 (타일 두께만큼의 차이는 봐준다)
          next if p.z.to_f < s.z.to_f + hgt - 1.0 * MM         # 젠다이 윗면보다 위
          next if best && best[:dist] <= dist.abs
          a = 0.0; b = len
          margins = g.get_attribute(JD, 'cap_margins')
          long = g.get_attribute(JD, 'long') ? true : false
          # 표시가 없는 예전 젠다이: 벽 끝에서 끝까지 꽉 찬 것(양 끝이 벽에 닿은 것)을 롱젠다이로 본다
          long ||= margins.is_a?(Array) && margins.size == 2 && margins.all? { |m| m.to_f.abs < 1.0e-6 } && len > (SHOWER + 350.0) * MM
          if long
            sw = g.get_attribute(JD, 'shower').to_f
            sw = SHOWER * MM if sw <= 0
            if len - sw > 350.0 * MM
              d[5].to_s == '오른쪽' ? (b -= sw) : (a += sw)          # 바닥까지 내려오는 쪽 = 샤워공간
            else
              long = false
            end
          end
          best = { dist: dist.abs, a: s.offset(u, a + 1.0e-9), b: s.offset(u, b), long: long, len: (b - a) / MM, total: len / MM, top: s.z.to_f + hgt }
        end
        best
      rescue StandardError => e
        DabinLibrary.log("젠다이 찾기 오류: #{e.class}: #{e.message}")
        nil
      end

      # 젠다이용 욕조수전: 마우스가 젠다이(앞면·윗면)나 그 위 벽에 있으면 → 그 젠다이 (벽 면 위의 시작점 s, 길이 방향 u, 방 쪽 out, 윗면 높이 top, 샤워공간 구간)
      def self.near(model, p)
        best = nil
        jendais(model).each do |g, t|
          d = g.get_attribute(JD, 'dims')
          next unless d.is_a?(Array) && d.size >= 6
          len = d[0].to_f; hgt = d[1].to_f; dep = d[2].to_f
          u = t.xaxis; out = t.yaxis
          next if u.length.to_f < 1.0e-9 || out.length.to_f < 1.0e-9
          u.normalize!; out.normalize!
          s = t.origin
          v = p - s
          along = v % u; dist = v % out
          next if along < -1.0 * MM || along > len + 1.0 * MM
          next if dist < -30.0 * MM || dist > dep + 30.0 * MM
          next if p.z.to_f < s.z.to_f - 1.0 * MM
          next if best && best[:dist] <= dist.abs
          margins = g.get_attribute(JD, 'cap_margins')
          long = g.get_attribute(JD, 'long') ? true : false
          long ||= margins.is_a?(Array) && margins.size == 2 && margins.all? { |m| m.to_f.abs < 1.0e-6 } && len > (SHOWER + 350.0) * MM
          shower = nil
          if long
            sw = g.get_attribute(JD, 'shower').to_f
            sw = SHOWER * MM if sw <= 0
            shower = (d[5].to_s == '오른쪽' ? [len - sw, len] : [0.0, sw]) if len - sw > 350.0 * MM
          end
          best = { dist: dist.abs, s: s, u: u, out: out, len: len, dep: dep, top: s.z.to_f + hgt, shower: shower }
        end
        best
      rescue StandardError => e
        DabinLibrary.log("젠다이 찾기 오류: #{e.class}: #{e.message}")
        nil
      end

      # 젠다이 앞에 놓인 욕조 → 젠다이 길이 방향으로 본 욕조의 가운데 (없으면 nil)
      def self.tub_center(model, jd, at = nil)
        hit = nil
        walk = lambda do |ents, tr, depth|
          ents.each do |e|
            next unless (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e.valid? && !e.hidden? && e.layer.visible?
            t = tr * e.transformation
            df = e.definition
            nm = "#{e.name} #{df.name} #{e.get_attribute(DICT, 'src') || df.get_attribute(DICT, 'src')}"
            if nm.include?('욕조') && !nm.include?('수전')
              b = df.bounds
              cs = (0..7).map { |i| b.corner(i).transform(t) - jd[:s] }
              al = cs.map { |v| v % jd[:u] }; ds = cs.map { |v| v % jd[:out] }
              lo = [al.min, 0.0].max; hi = [al.max, jd[:len]].min
              next if hi - lo < 300.0 * MM                                             # 젠다이와 나란히 겹쳐 있어야 한다
              next if at && (at < al.min - 200.0 * MM || at > al.max + 200.0 * MM)     # (젠다이 없는 벽) 마우스가 욕조 앞 벽 위에 있을 때만
              next if ds.min > jd[:dep] + 300.0 * MM || ds.max < jd[:dep]            # 젠다이 바로 앞
              next if cs.map(&:z).min + jd[:s].z.to_f > jd[:top]
              hit = [ds.min, (al.min + al.max) / 2.0, cs.map(&:z).max + jd[:s].z.to_f] if hit.nil? || ds.min < hit[0]
              next
            end
            walk.call(df.entities, t, depth + 1) if depth < 1 && df.group?
          end
        end
        walk.call(model.entities, Geom::Transformation.new, 0)
        hit && [hit[1], hit[2]]          # [길이 방향 가운데, 욕조 윗선 높이]
      rescue StandardError => e
        DabinLibrary.log("욕조 찾기 오류: #{e.class}: #{e.message}")
        nil
      end

      def self.factor(x, cuts)
        f = 0.0
        cuts.each { |cx, cf| f = cf if x >= cx }
        f
      end

      # 넣은 욕실장(inst)의 길이를 target(mm)로 바꾼다. 소스의 가로(x) 방향으로, 정해 둔 자리 뒤쪽만 따라 움직인다 → 테두리·부속의 굵기는 그대로다
      def self.stretch(inst, target, cuts)
        # 보관함에서 불러온 원본 소스는 그대로 두고, 이 욕실장만의 사본을 만들어 그것을 늘린다
        # (이 소스를 처음 넣었을 때는 make_unique 가 사본을 만들지 않으므로, 잠깐 하나 더 놓았다가 지운다)
        tmp = inst.parent.entities.add_instance(inst.definition, inst.transformation)
        inst.make_unique
        tmp.erase!
        defn = inst.definition
        b0 = defn.bounds
        size0 = [b0.height.to_f, b0.depth.to_f]
        x0 = defn.bounds.min.x.to_f
        delta = target * MM - defn.bounds.width.to_f
        return 0.0 if delta.abs < 0.5 * MM
        tol = 0.5
        # base = 이 묶음이 이미 통째로 옮겨진 만큼 (배수). 속의 점은 그보다 더 가야 하는 만큼만 옮긴다
        walk = lambda do |ents, tr, base|
          vs = []; vecs = []
          # 옮길 만큼을 그 묶음 안의 좌표로 바꾼다. 점을 옮겨서 뺀다 — 크기가 바뀐 채 들어 있는 묶음(변환에 배율이 든 것)은 방향(벡터)을 바로 바꾸면 값이 틀어진다
          # 변환을 직접 풀어서 구한다 (크기가 바뀐 채 들어 있는 묶음 — 변환에 배율이 든 것 — 은 스케치업의 벡터 변환·역변환 값이 틀어지는 일이 있다)
          m = tr.to_a
          ax = [m[0], m[1], m[2]]; ay = [m[4], m[5], m[6]]; az = [m[8], m[9], m[10]]; sw = m[15].to_f
          cross = lambda { |p1, p2| [p1[1] * p2[2] - p1[2] * p2[1], p1[2] * p2[0] - p1[0] * p2[2], p1[0] * p2[1] - p1[1] * p2[0]] }
          cyz = cross.call(ay, az); czx = cross.call(az, ax); cxy = cross.call(ax, ay)
          det = ax[0] * cyz[0] + ax[1] * cyz[1] + ax[2] * cyz[2]
          raise '묶음의 변환을 풀 수 없습니다' if det.abs < 1.0e-12
          local = lambda do |_root_pt, f|
            d = delta * f * sw
            Geom::Vector3d.new(d * cyz[0] / det, d * czx[0] / det, d * cxy[0] / det)
          end
          # 호·원은 낱선으로 풀어 놓고 옮긴다 (호의 점을 옮기면 스케치업이 호 전체의 크기를 바꿔 버려서 모양이 틀어진다)
          ents.grep(Sketchup::Edge).each { |e| e.explode_curve if e.valid? && e.curve }
          ents.grep(Sketchup::Edge).flat_map(&:vertices).uniq.each do |v|
            rp = v.position.transform(tr)
            f = factor((rp.x.to_f - x0) / MM, cuts) - base
            next if f.abs < 1.0e-9
            vs << v
            vecs << local.call(rp, f)
          end
          ents.transform_by_vectors(vs, vecs) unless vs.empty?
          ents.to_a.each do |e|
            next unless e.valid? && (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance))
            t = tr * e.transformation
            b = e.definition.bounds
            xs = (0..7).map { |i| (b.corner(i).transform(t).x.to_f - x0) / MM }
            lo = xs.min; hi = xs.max
            if cuts.any? { |cx, _| cx > lo + tol && cx < hi - tol }
              # 걸쳐 있는 것: 왼쪽 끝이 가야 하는 만큼은 통째로 옮기고, 속으로 들어가 나머지 점만 더 옮긴다
              # (같은 것을 여러 번 쓴 묶음은 따로 떼어서. 속의 점을 전부 한꺼번에 옮기면 모양이 틀어지는 일이 있어서 이렇게 나눈다)
              e.make_unique
              f0 = factor(lo + tol, cuts)
              e.transform!(Geom::Transformation.translation(local.call(nil, f0 - base))) if (f0 - base).abs > 1.0e-9
              walk.call(e.definition.entities, t, f0)
            else
              f = factor((lo + hi) / 2.0, cuts) - base          # 한쪽에 통째로 들어 있는 것: 통째로 옮긴다
              e.transform!(Geom::Transformation.translation(local.call(nil, f))) if f.abs > 1.0e-9
            end
          end
        end
        walk.call(defn.entities, Geom::Transformation.new, 0.0)
        defn.invalidate_bounds
        b1 = defn.bounds          # 길이만 바뀌어야 한다 — 깊이·높이가 달라졌으면 잘못 늘어난 것이니 넣기를 되돌린다
        if (b1.width.to_f - target * MM).abs > 1.0 * MM || (b1.height.to_f - size0[0]).abs > 1.0 * MM || (b1.depth.to_f - size0[1]).abs > 1.0 * MM
          raise "욕실장 길이를 바꾸다 모양이 틀어졌습니다 (#{(b1.width / MM).round} × #{(b1.height / MM).round} × #{(b1.depth / MM).round})"
        end
        delta / MM
      end
    end

    class Tool
      @@cursor = nil unless defined?(@@cursor)

      def initialize(defn, tab, name)
        @defn = defn; @tab = tab; @name = name
        @rec = name.include?('매립') ? Place.recess(defn, Place.memo(tab, name)['plate']) : nil
        @stick = @rec ? nil : Place.stick(tab, name)          # 닿은 면에 붙는 소스인가 (:top 천장용 / :back 벽용 / nil 세워 두는 것)
        saved = Place.memo(tab, name)['back']
        @back = saved.is_a?(Integer) ? saved % 8 : (@rec ? @rec[:back] : guess)
        # 봉처럼 눕혀 저장된 소스(슬라이드바 수전 등)는 벽에 세운 자세(4~7)만 쓴다.
        # (Tab 이 '눕힌 채 벽에 붙이는 자세'(0~3)까지 돌고 그 값이 저장돼서, 한 번 잘못 눌린 소스는 그 뒤로 계속 벽에서 가로로 튀어나온 채 나왔다)
        @lying = !@rec && (b0 = @defn.bounds) && DabinLibrary.bar_lying?(b0.width.to_f, b0.height.to_f, b0.depth.to_f) ? true : false          # 봉 모양만 (식탁처럼 넓고 낮은 가구는 해당 없음)
        @back = 4 if @lying && @back < 4
        # 바닥에 놓는 가구(식탁·침대·소파 등)는 세워 붙이는 자세(5~8)가 없다 — Tab 은 놓인 채로 방향만 돌린다
        @floor = !@rec && !@stick && !@lying && tab.to_s =~ /식탁|침대|소파|쇼파|의자|테이블|책상|협탁/ && tab.to_s !~ /등\z/ ? true : false
        @back %= 4 if @floor
      end

      # 매립형이 아닌 소스의 첫 방향: 저장된 그대로 세워서, 저장할 때의 뒤쪽(y가 큰 쪽)을 벽에 붙인다.
      # 길쭉한 것이 납작하게 누운 채 저장돼 있으면(슬라이드바 수전처럼 길이 900 이상에 높이가 가장 작은 것) 벽에 세워 붙인다.
      def guess
        b = @defn.bounds
        x = b.width.to_f; y = b.height.to_f; z = b.depth.to_f
        (z < x && z < y && [x, y].max >= 900 * MM) || DabinLibrary.bar_lying?(x, y, z) ? 4 : 0
      end

      def activate
        @ip = Sketchup::InputPoint.new
        @fr = nil; @wall = nil
        help
      end

      def deactivate(view)
        view.invalidate
      end

      def resume(view)
        help
        view.invalidate
      end

      def help
        Sketchup.status_text = "소스 보관함 — #{@name}: #{@stick ? '벽·천장·바닥 어디든 닿은 면에 붙습니다' : '벽 면에 대면 벽 앞으로 붙습니다'}#{@rec ? ' (매립형: 벽·상판 등 닿은 면 속으로 몸통이 들어가고 그 면을 뚫습니다)' : ''}. 클릭 = 넣기 · Tab = 방향 바꾸기 (#{@floor ? "지금 #{@back + 1}/4" : "지금 #{@back + 1}/8, 1~4 세운 채 돌리기 · 5~8 눕혀 저장된 것 세워 붙이기"}) · Esc/스페이스 = 그만"
      end

      def onSetCursor
        @@cursor ||= begin
          ic = File.join(File.dirname(__FILE__), 'cursor.png')
          File.exist?(ic) ? UI.create_cursor(ic, 1, 1) : nil
        end
        UI.set_cursor(@@cursor) if @@cursor
      end

      def locate(view, x, y)
        @ip.pick(view, x, y)
        return nil unless @ip.valid?
        n = nil
        @ceil = false
        f = @ip.face
        if f
          nn = f.normal.transform(@ip.transformation)
          if nn.length.to_f > 1.0e-9
            nn.normalize!
            seen = nn % view.camera.direction > 0 ? nn.reverse : nn          # 보고 있는 쪽을 향한 면 방향
            @ceil = seen.z < -0.7                                             # 아래를 보는 면 = 천장
            if nn.z.abs < 0.3 || @rec || @stick                    # 매립형과 면에 붙는 소스는 벽뿐 아니라 상판·바닥·천장처럼 닿은 면 어디든 붙는다
              nn.reverse! if nn % view.camera.direction > 0       # 보고 있는 쪽이 방 쪽
              n = nn
            end
          end
        end
        # 세면수전: 세면대 위에 올리면 수전 구멍에 붙고 세면대 정면을 본다
        if !@rec && @tab.to_s.include?('세면수전')
          sn = Basin.snap(@defn, @ip, @back, @spin.to_i)
          if sn
            @wall = nil
            return @fr = sn
          end
        end
        # 젠다이용 욕조수전: 젠다이나 그 위 벽에 대면 벽에 붙고, 욕조 가운데(없으면 샤워공간 · 젠다이 가운데)에 온다
        if !@rec && @tab.to_s =~ /욕조\s*수전|해바라기/ && (fj = @name.to_s.include?('젠다이') ? faucet_on_jendai(view) : faucet_on_wall(view, n))
          @fit = nil; @gaps = nil
          @wall = fj[:jd][:out]
          return @fr = fj
        end
        if !@rec && @stick == :corner && n && n.z.abs < 0.3 && (fc = Place.frame_corner(@defn, @ip, n))
          @fit = nil; @gaps = nil
          @wall = n
          return @fr = fc
        end
        @wall = n
        @fr = Place.frame(@defn, @ip.position, n, @back, (n && @rec) ? @rec[:embed] : 0.0, @rec, @ceil, @stick)
        @fit = nil
        basin_height(view, n) if n && n.z.abs < 0.3 && HEIGHTS.any? { |k, _| @tab.to_s.include?(k) }
        fit_to_jendai(view, n) if n && !@rec && n.z.abs < 0.3 && Fit.cabinet?(@tab)
        @gaps = gaps(view, (@fr && @fr[:at]) || @ip.position, n)
      rescue StandardError => e
        DabinLibrary.log("자리 찾기 오류: #{e.class}: #{e.message}")
        @fr = nil
        @gaps = nil
      end

      FAUCET_DROP = 170.0 unless defined?(FAUCET_DROP)          # 젠다이 윗면에서 수전 기준점(몸통 가운데)까지 내려오는 길이 (mm)

      def faucet_on_jendai(view)
        jd = Fit.near(view.model, @ip.position)
        return nil unless jd
        tub = Fit.tub_center(view.model, jd)
        c, label = if tub then [tub[0], '욕조 가운데']
                   elsif jd[:shower] then [(jd[:shower][0] + jd[:shower][1]) / 2.0, '샤워공간 가운데']
                   else [jd[:len] / 2.0, '젠다이 가운데'] end
        w = jd[:s].offset(jd[:u], c + 1.0e-9)
        p0 = Geom::Point3d.new(w.x, w.y, jd[:top])
        fr = Place.frame(@defn, p0, jd[:out], @back, 0.0, nil, false, @stick)
        right = fr[:right]; into = fr[:into]
        dot = lambda { |q, v| Geom::Vector3d.new(q.x, q.y, q.z) % v }
        us = fr[:corners].map { |q| dot.call(q, right) }
        dx = dot.call(p0, right) - (us.min + us.max) / 2.0
        oz = fr[:tr].origin.z.to_f
        # 젠다이 앞면보다 벽 쪽에 있는 부분(슬라이드바 · 호스)은 젠다이 윗면 위에 있어야 한다
        @low ||= {}
        key = [@back, (jd[:dep] / MM).round]
        unless @low.key?(key)
          lim = dot.call(p0, into) - jd[:dep] + 5.0 * MM
          low = nil
          walk = lambda do |ents, tr|
            ents.each do |e|
              if e.is_a?(Sketchup::Edge)
                [e.start, e.end].each do |vx|
                  q = vx.position.transform(tr)
                  low = q.z.to_f if dot.call(q, into) > lim && (low.nil? || q.z.to_f < low)
                end
              elsif e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
                walk.call(e.definition.entities, tr * e.transformation)
              end
            end
          end
          walk.call(@defn.entities, fr[:tr])
          @low[key] = low ? low - oz : nil
        end
        drop = FAUCET_DROP * MM
        drop = [drop, @low[key] - 10.0 * MM].min if @low[key]
        mv = Geom::Transformation.translation(Geom::Vector3d.new(right.x * dx, right.y * dx, jd[:top] - drop - oz))
        { tr: mv * fr[:tr], into: into, right: right, up: fr[:up], corners: fr[:corners].map { |q| q.transform(mv) }, jd: jd, label: "#{label} · 젠다이 벽에 붙임" }
      rescue StandardError => e
        DabinLibrary.log("젠다이 수전 자리 오류: #{e.class}: #{e.message}")
        nil
      end

      # 벽 어디에 대든 정해진 높이로 잡는 소스 (그 자리 바닥에서, mm · 좌우는 마우스 자리 그대로): 탭 이름 → [높이, 기준(:top 윗선 / :mid 가운데), 표시 글]
      remove_const(:HEIGHTS) if const_defined?(:HEIGHTS, false)
      HEIGHTS = {
        '세면대'   => [850.0, :top, '윗선 높이 850'],
        '수건걸이' => [1400.0, :mid, '가운데 높이 1400'],
        '휴지걸이' => [850.0, :mid, '가운데 높이 850']          # 건설공사 표준시방서(위생기구 설비공사)의 휴지걸이 중심 높이 650~900 안에서, 앉아서 손이 닿는 높이
      }.freeze

      # 그 자리의 바닥 높이 (욕실은 바닥이 다른 방과 높이가 다를 수 있다). 사이에 걸리는 소스·가구(수건걸이, 욕실장, 욕조 등)는 지나친다
      def floor_under(view, from)
        8.times do
          hit = view.model.raytest([from, Geom::Vector3d.new(0, 0, -1)], true)
          return 0.0 unless hit
          thing = hit[1].any? do |e|
            e.is_a?(Sketchup::ComponentInstance) ||
              (e.is_a?(Sketchup::Group) && (e.name.to_s.include?('욕조') || %w[DabinLibrary DabinFurniture DabinLight DabinAppliance DabinCove].any? { |k| e.attribute_dictionary(k) }))
          end
          return hit[0].z.to_f unless thing
          from = hit[0].offset(Geom::Vector3d.new(0, 0, -1), 1.0 * MM)
        end
        0.0
      end

      def basin_height(view, n)
        hgt, ref, label = HEIGHTS.find { |k, _| @tab.to_s.include?(k) }[1]
        pos = @ip.position
        out = Geom::Vector3d.new(n.x, n.y, 0); out.normalize!
        from = pos.offset(out, 200.0 * MM)
        floor = floor_under(view, from)
        zs = @fr[:corners].map { |q| q.z.to_f }
        at = ref == :top ? zs.max : (zs.min + zs.max) / 2.0
        if @rec          # 매립형(매립 휴지걸이 등): 넣을 자리 자체를 옮긴다 — 벽을 뚫는 자리도 같이 옮겨진다
          p2 = Geom::Point3d.new(pos.x, pos.y, pos.z.to_f + floor + hgt * MM - at)
          @fr = Place.frame(@defn, p2, n, @back, @rec[:embed], @rec, @ceil, @stick).merge(at: p2, label: label)
          return
        end
        mv = Geom::Transformation.translation(Geom::Vector3d.new(0, 0, floor + hgt * MM - at))
        @fr = @fr.merge(tr: mv * @fr[:tr], corners: @fr[:corners].map { |q| q.transform(mv) }, jd: { out: n }, label: label)
      rescue StandardError => e
        DabinLibrary.log("높이 맞추기 오류: #{e.class}: #{e.message}")
      end

      # 일반 욕조수전 · 해바라기 수전: 벽에 붙이고 가운데를 잡는다 (높이는 마우스 높이 그대로).
      #   젠다이가 있는 벽: 욕조 가운데 → 샤워공간 가운데 → 젠다이 가운데 (젠다이 윗면보다 아래로는 내려가지 않는다)
      #   젠다이가 없는 벽: 그 벽에 붙은 욕조 위에 마우스가 있으면 욕조 가운데. 욕조도 없으면 마우스 자리 그대로 (nil)
      TUB_RISE = 200.0 unless defined?(TUB_RISE)          # 욕조 위에 다는 수전: 욕조 윗선에서 몸통까지 (mm)
      remove_const(:FAUCET_H) if const_defined?(:FAUCET_H, false)
      FAUCET_H = 900.0          # 일반 욕조수전 · 해바라기 수전의 몸통 높이 (그 자리 바닥에서, mm)

      def faucet_on_wall(view, n)
        pos = @ip.position
        jd = Fit.near(view.model, pos)
        if jd
          tub = Fit.tub_center(view.model, jd)
          c, label = if tub then [tub[0], '욕조 가운데']
                     elsif jd[:shower] then [(jd[:shower][0] + jd[:shower][1]) / 2.0, '샤워공간 가운데']
                     else [jd[:len] / 2.0, '젠다이 가운데'] end
          low = jd[:top] + 100.0 * MM          # 젠다이가 있는 벽: 수전 몸통이 젠다이 윗면보다 위에 오게
        else
          return nil unless n && n.z.abs < 0.3
          out = Geom::Vector3d.new(n.x, n.y, 0); out.normalize!
          u = Geom::Vector3d.new(-out.y, out.x, 0)
          half = 3000.0 * MM
          jd = { s: pos.offset(u, -half), u: u, out: out, len: 2 * half, dep: 0.0, top: 1.0e9, shower: nil }
          tub = Fit.tub_center(view.model, jd, half)
          label = tub ? '욕조 가운데' : nil          # 욕조도 젠다이도 없는 벽: 좌우는 마우스 자리 그대로
          c = tub ? tub[0] : half
          low = nil
        end
        w = jd[:s].offset(jd[:u], c + 1.0e-9)
        floor = floor_under(view, Geom::Point3d.new(w.x, w.y, pos.z.to_f).offset(jd[:out], jd[:dep] + 200.0 * MM))
        z = floor + FAUCET_H * MM          # 수전 몸통(소스의 기준점) 높이
        z = tub[1] + TUB_RISE * MM if tub          # 욕조 위: 욕조 윗선에서 200 위
        z = low if low && z < low
        p0 = Geom::Point3d.new(w.x, w.y, z)
        fr = Place.frame(@defn, p0, jd[:out], @back, 0.0, nil, false, @stick)          # 소스의 뒷면이 벽 면에 붙는다
        right = fr[:right]
        dot = lambda { |q, v| Geom::Vector3d.new(q.x, q.y, q.z) % v }
        us = fr[:corners].map { |q| dot.call(q, right) }
        dx = label ? dot.call(p0, right) - (us.min + us.max) / 2.0 : dot.call(p0, right) - dot.call(fr[:tr].origin, right)
        mv = Geom::Transformation.translation(Geom::Vector3d.new(right.x * dx, right.y * dx, z - fr[:tr].origin.z.to_f))
        { tr: mv * fr[:tr], into: fr[:into], right: right, up: fr[:up], corners: fr[:corners].map { |q| q.transform(mv) }, jd: jd, label: "#{label ? label + ' · ' : ''}몸통 높이 #{((z - floor) / MM).round}" }
      rescue StandardError => e
        DabinLibrary.log("수전 자리 오류: #{e.class}: #{e.message}")
        nil
      end

      CAB_LIFT = 300.0 unless defined?(CAB_LIFT)          # 젠다이 윗면에서 욕실장 아랫선까지 (mm)

      # 욕실장: 마우스 아래(같은 벽)에 젠다이가 있으면 그 길이에 맞춘 자리와 길이를 잡는다 (@fit). 높이는 마우스 높이 그대로
      def fit_to_jendai(view, n)
        jd = Fit.find(view.model, @ip.position, n)
        return unless jd
        lift = jd[:top] + CAB_LIFT * MM          # 욕실장 아랫선 = 젠다이 윗면에서 300 위
        cuts = Fit::CUTS[@name]
        unless cuts && @back % 8 < 4 && [0, 2].include?(@back % 4)          # 길이가 늘어나는 욕실장만 젠다이 길이에 맞춘다 (가로가 소스의 x 방향일 때). 나머지 장은 좌우는 마우스 자리 그대로, 높이만 맞춘다
          mv = Geom::Transformation.translation(Geom::Vector3d.new(0, 0, lift - @fr[:corners].map { |q| q.z.to_f }.min))
          @fr = @fr.merge(tr: mv * @fr[:tr], corners: @fr[:corners].map { |q| q.transform(mv) }, jd: { out: n }, label: "젠다이 위 #{CAB_LIFT.round}")
          return
        end
        right = @fr[:right]; into = @fr[:into]
        dot = lambda { |q, v| Geom::Vector3d.new(q.x, q.y, q.z) % v }
        ua = dot.call(jd[:a], right); ub = dot.call(jd[:b], right)
        lo = [ua, ub].min; hi = [ua, ub].max
        us = @fr[:corners].map { |q| dot.call(q, right) }
        l0 = us.max - us.min                                  # 지금 소스의 길이
        target = [(hi - lo) / MM - 2 * Fit::SIDE, Fit::SHORTEST[@name] || 300.0].max
        left = lo + Fit::SIDE * MM
        pos = @ip.position
        pi = dot.call(pos, into)
        p = Geom::Point3d.new(right.x * left + into.x * pi, right.y * left + into.y * pi, lift)
        @fr = Place.frame(@defn, p, n, @back, 0.0, nil, false, @stick)
        if cuts          # 미리보기 상자를 늘어난 길이로
          grow = target * MM - l0
          mid = left + l0 / 2.0
          @fr[:corners] = @fr[:corners].map { |q| dot.call(q, right) > mid ? Geom::Point3d.new(q.x + right.x * grow, q.y + right.y * grow, q.z) : q }
        end
        @fit = { p: p, target: target, cuts: cuts, jd: jd }
      rescue StandardError => e
        DabinLibrary.log("젠다이에 맞추기 오류: #{e.class}: #{e.message}")
        @fit = nil
      end

      def onMouseMove(_flags, x, y, view)
        @lx = x; @ly = y
        locate(view, x, y)
        view.invalidate
      end

      # 마우스 자리에서 그 공간의 끝(벽·바닥·천장·가구 등 처음 닿는 것)까지의 거리 네 방향. [[시작점, 끝점, 거리(mm)], …]
      #   벽에 댔으면 그 벽 면을 따라 좌우·위아래, 바닥·천장이면 가로·세로
      def gaps(view, p, n)
        nv = n || Geom::Vector3d.new(0, 0, 1)
        o = p.offset(nv, 5.0 * MM)                                   # 면에서 살짝 떼고 잰다 (그 면 자체에 걸리지 않게)
        if @fr && n
          dirs = [@fr[:right], @fr[:right].reverse, @fr[:up], @fr[:up].reverse]
        elsif nv.z.abs < 0.3
          h = Geom::Vector3d.new(-nv.y, nv.x, 0); h.normalize!
          dirs = [h, h.reverse, Geom::Vector3d.new(0, 0, 1), Geom::Vector3d.new(0, 0, -1)]
        else
          dirs = [Geom::Vector3d.new(1, 0, 0), Geom::Vector3d.new(-1, 0, 0), Geom::Vector3d.new(0, 1, 0), Geom::Vector3d.new(0, -1, 0)]
        end
        out = []
        dirs.each do |d|
          r = view.model.raytest([o, d])
          next unless r
          dist = o.distance(r[0]).to_f
          next if dist < 1.0 * MM
          out << [o, r[0], (dist / MM).round]
        end
        out
      rescue StandardError
        []
      end

      def onKeyDown(key, _repeat, _flags, view)
        return false unless key == 9
        if @fr && @fr[:snap]          # 세면대 구멍에 붙어 있을 때: 그 자리에서 90도씩만 돌린다 (저장하지 않음)
          @spin = (@spin.to_i + 1) % 4
          locate(view, @lx, @ly) if @lx
          view.invalidate
          return true
        end
        @back = @lying ? 4 + (@back + 1) % 4 : (@back + 1) % (@floor ? 4 : 8)
        Place.remember(@tab, @name, @back)
        help
        locate(view, @lx, @ly) if @lx
        view.invalidate
        true
      end

      def onCancel(_reason, view)
        view.model.select_tool(nil)
      end

      def getExtents
        bb = Geom::BoundingBox.new
        @fr[:corners].each { |q| bb.add(q) } if @fr
        bb
      end

      # 넣기 전 미리보기: 소스 크기의 상자, 방을 보는 앞면은 색을 칠하고 '앞' 이라고 쓴다. 매립형은 벽 면 자리를 주황 선으로 보여 준다
      def draw(view)
        @ip.draw(view) if @ip && @ip.valid? && @ip.display?
        return unless @fr
        c = @fr[:corners]
        into = @fr[:into]
        key = lambda { |q| Geom::Vector3d.new(q.x, q.y, q.z) % into }
        srt = c.sort_by { |q| key.call(q) }
        front = srt.first(4); rear = srt.last(4)
        order = lambda do |four|
          cx = four.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % @fr[:right] }.inject(:+) / 4.0
          cz = four.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % @fr[:up] }.inject(:+) / 4.0
          four.sort_by { |q| Math.atan2((Geom::Vector3d.new(q.x, q.y, q.z) % @fr[:up]) - cz, (Geom::Vector3d.new(q.x, q.y, q.z) % @fr[:right]) - cx) }
        end
        f4 = order.call(front); r4 = order.call(rear)
        blue = Sketchup::Color.new(30, 90, 200)
        view.line_stipple = ''
        view.drawing_color = Sketchup::Color.new(40, 110, 230, 60)
        view.draw(GL_QUADS, f4)
        view.line_width = 2
        view.drawing_color = blue
        view.draw(GL_LINE_LOOP, f4)
        view.draw(GL_LINE_LOOP, r4)
        view.draw(GL_LINES, f4.zip(r4).flatten)
        if @wall && @rec
          d0 = key.call(rear[0]) - @rec[:embed]
          ring = r4.map { |q| q.offset(into, d0 - key.call(q)) }
          view.drawing_color = Sketchup::Color.new(240, 140, 30)
          view.line_width = 3
          view.draw(GL_LINE_LOOP, ring)
        end
        unless (@gaps || []).empty?          # 그 공간의 끝까지 치수 (빨간 선과 숫자)
          red = Sketchup::Color.new(215, 50, 40)
          view.line_width = 2
          view.line_stipple = ''
          view.drawing_color = red
          view.draw(GL_LINES, @gaps.flat_map { |g| [g[0], g[1]] })
          @gaps.each do |g|
            sg = view.screen_coords(Geom::Point3d.linear_combination(0.5, g[0], 0.5, g[1]))
            begin
              view.draw_text(Geom::Point3d.new(sg.x + 6, sg.y - 16, 0), g[2].to_s, color: red, size: 13, bold: true)
            rescue StandardError
              view.draw_text(Geom::Point3d.new(sg.x + 6, sg.y - 16, 0), g[2].to_s)
            end
          end
        end
        view.draw_text(Geom::Point3d.new(@lx + 44, @ly + 40, 0), @fr[:label]) if @fr && @fr[:label] && @lx
        if @fit && @lx          # 젠다이에 맞춰진 길이 (커서와 떨어뜨려 쓴다)
          jd = @fit[:jd]
          txt = "#{jd[:long] ? "롱젠다이 #{jd[:total].round} − 샤워 #{(jd[:total] - jd[:len]).round}" : "젠다이 #{jd[:total].round}"} → 욕실장 #{@fit[:target].round}#{@fit[:cuts] ? ' (양쪽 30)' : ' (길이 그대로 · 가운데)'}"
          view.draw_text(Geom::Point3d.new(@lx + 44, @ly + 40, 0), txt)
        end
        mid = Geom::Point3d.linear_combination(0.5, f4[0], 0.5, f4[2])
        sc = view.screen_coords(mid)
        begin
          view.draw_text(Geom::Point3d.new(sc.x - 8, sc.y - 8, 0), '앞', color: blue, size: 13, bold: true)
        rescue StandardError
          view.draw_text(Geom::Point3d.new(sc.x - 8, sc.y - 8, 0), '앞')
        end
      rescue StandardError => e
        DabinLibrary.log("미리보기 오류: #{e.class}: #{e.message}")
      end

      def onLButtonDown(_flags, x, y, view)
        locate(view, x, y)
        unless @fr
          UI.beep
          return
        end
        model = view.model
        model.start_operation('소스 넣기', true)
        begin
          if @fr[:snap]
            inst = model.active_entities.add_instance(@defn, model.edit_transform.inverse * @fr[:tr]); holes = 0
            DabinLibrary.log('세면대 수전 구멍에 맞춰 넣음')
          elsif @fr[:corner]          # 코너에 붙는 소스: 미리 보인 그 자리 그대로 넣는다
            inst = model.active_entities.add_instance(@defn, model.edit_transform.inverse * @fr[:tr]); holes = 0
            inst.set_attribute(DICT, 'src', "#{@tab}/#{@name}")
            inst.definition.set_attribute(DICT, 'src', "#{@tab}/#{@name}")
          elsif @fr[:jd]
            inst = model.active_entities.add_instance(@defn, model.edit_transform.inverse * @fr[:tr]); holes = 0
            DabinLibrary.log("자리 맞춤: #{@name} → #{@fr[:label]}")
          elsif @fit
            # 욕실장을 젠다이에 맞춰 넣는다: 넣고 → 길이를 바꾸고 → 바뀐 길이로 자리를 다시 잡는다 (왼쪽 끝이 틈 30 자리에 오게)
            inst, holes = Place.put(model, @defn, @fit[:p], @wall, @back, nil, false, @stick)
            if @fit[:cuts]
              grew = Fit.stretch(inst, @fit[:target], @fit[:cuts])
              fr2 = Place.frame(inst.definition, @fit[:p], @wall, @back, 0.0, nil, false, @stick)
              inst.transformation = model.edit_transform.inverse * fr2[:tr]
              inst.set_attribute(DICT, 'src', "#{@tab}/#{@name}")
              inst.definition.set_attribute(DICT, 'src', "#{@tab}/#{@name}")
            end
            DabinLibrary.log("젠다이에 맞춤: #{@name} #{@fit[:jd][:long] ? '롱젠다이' : '젠다이'} #{@fit[:jd][:total].round} → 쓸 수 있는 길이 #{@fit[:jd][:len].round} → 욕실장 #{@fit[:target].round}#{@fit[:cuts] ? " (#{grew.to_f.round} 늘림)" : ' (길이 그대로, 가운데)'}")
          else
            inst, holes = Place.put(model, @defn, @fr[:at] || @ip.position, @wall, @back, @rec, @ceil, @stick)
          end
          model.commit_operation
          model.selection.clear
          model.selection.add(inst) if inst && inst.valid?
          DabinLibrary.log("넣음: #{@tab}/#{@name} 벽 #{@wall ? '있음' : '없음'} 방향 #{@back}#{@rec ? " 매립 #{(@rec[:embed] / MM).round} 뚫은 겹 #{holes}" : ''}")
          model.select_tool(nil)
        rescue StandardError => e
          model.abort_operation
          DabinLibrary.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
          UI.beep
          Sketchup.status_text = "넣지 못했습니다: #{e.message}"
        end
      end
    end
  end

  def self.place(tab, name)
    path = File.join(root, tab, "#{name}.skp")
    unless File.exist?(path)
      UI.messagebox('파일을 찾을 수 없습니다.')
      return
    end
    model = Sketchup.active_model
    defn = begin
      model.definitions.load(path, allow_newer: true)
    rescue ArgumentError
      model.definitions.load(path)
    end
    unless defn
      UI.messagebox('소스를 불러오지 못했습니다.')
      return
    end
    # 소스 안의 이름(개체 정보의 "정의")을 보관함 이름과 같게 맞춘다:
    #   '그룹411#2' 같은 자동 이름이거나, 같은 이름이 이미 있어서 스케치업이 '이름#2' 로 붙인 경우
    dn0 = defn.name.to_s.strip
    if dn0.empty? || dn0 =~ /\A(Group|그룹|组|Component|컴포넌트|구성\s*요소|Untitled|제목\s*없음|무제)\s*#?\d*(\s*#\s*\d+)?\z/i || dn0.sub(/\s*#\d+\z/, '') == name
      begin
        if dn0 != name
          # 그 이름을 먼저 차지한 것이 모델에서 안 쓰이는 것이면(예전에 불러왔다 지운 것 등) 비켜 주게 한다
          model.definitions.to_a.each { |x| x.name = model.definitions.unique_name("#{name} 예전") if x != defn && x.name == name && x.instances.empty? }
          defn.name = name
        end
      rescue StandardError
        nil
      end
    end
    defn.set_attribute(DICT, 'src', "#{tab}/#{name}") rescue nil          # 소스 보관함에서 넣은 소스라는 표시 (제안서가 이것을 보고 장면 아래에 확대해서 보여 준다)
    mm0 = Place.memo(tab, name)
    if mm0['thumb'].to_i != 3 && thumb(model, defn, File.join(root, tab, "#{name}.png"), (mm0['front'] || mm0['back']).to_i, Geom::Transformation.new, mm0['below'] ? true : false)
      (File.write(Place.side(tab, name), JSON.generate(Place.memo(tab, name).merge('thumb' => 3)), encoding: 'UTF-8') rescue nil)
    end
    model.select_tool(Place::Tool.new(defn, tab, name))        # 벽에 대면 벽 앞으로 붙고, 매립형은 벽을 뚫는다
    log("불러옴: #{tab}/#{name}")
  rescue StandardError => e
    log("불러오기 오류: #{e.class}: #{e.message}")
    UI.messagebox("불러오지 못했습니다.\n#{e.class}: #{e.message}")
  end

  # ---------------------------------------------------------------
  # 보관함 창
  # ---------------------------------------------------------------
  module Panel
    def self.icon_data
      f = File.join(File.dirname(__FILE__), 'icon.png')
      File.exist?(f) ? 'data:image/png;base64,' + Base64.strict_encode64(File.binread(f)) : ''
    rescue StandardError
      ''
    end

    def self.html
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;display:flex;flex-direction:column}
.head{display:flex;align-items:center;gap:10px;padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea}
.head img{width:28px;height:28px}
.head b{font-size:15px}
.head .sp{flex:1}
.btn{border:1px solid #cfd5df;background:#fff;border-radius:8px;font-family:inherit;font-size:12px;color:#3c4654;padding:6px 10px;cursor:pointer;white-space:nowrap}
.btn:hover{border-color:#2f7be5;color:#1857c2}
.btn.pri{background:#1f66d1;border-color:#1f66d1;color:#fff;font-weight:bold}
.btn.pri:hover{background:#1857c2;color:#fff}
.main{flex:1;display:flex;min-height:0}
.side{width:150px;background:#f7f8fa;border-right:1px solid #dde2ea;display:flex;flex-direction:column}
.tabs{flex:1;overflow-y:auto;padding:8px}
.tab{display:flex;align-items:center;gap:4px;padding:8px 9px;border-radius:8px;font-size:13px;cursor:pointer;margin-bottom:2px}
.tab:hover{background:#e7ebf2}
.tab.on{background:#1f66d1;color:#fff;font-weight:bold}
.tab .nm{flex:1;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.tab .ct{font-size:11px;opacity:.7}
.tab .ed{display:none;font-size:12px;padding:0 3px;border-radius:4px}
.tab:hover .ed{display:inline}
.tab .ed:hover{background:rgba(0,0,0,.15)}
.add{padding:8px;border-top:1px solid #dde2ea}
.add input{width:100%;font-family:inherit;font-size:12px;padding:7px 8px;border:1px solid #cfd5df;border-radius:8px;outline:none}
.add input:focus{border-color:#2f7be5}
.right{flex:1;display:flex;flex-direction:column;min-width:0}
.bar{display:flex;gap:8px;padding:10px 12px;background:#fff;border-bottom:1px solid #dde2ea;align-items:center}
.bar input{flex:1;min-width:0;font-family:inherit;font-size:13px;padding:7px 9px;border:1px solid #cfd5df;border-radius:8px;outline:none}
.bar input:focus{border-color:#2f7be5}
.grid{flex:1;overflow-y:auto;padding:12px;display:grid;grid-template-columns:repeat(auto-fill,minmax(118px,1fr));gap:10px;align-content:start}
.card{position:relative;background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:6px;cursor:pointer;text-align:center}
.card:hover{border-color:#2f7be5;box-shadow:0 2px 8px rgba(30,70,150,.18)}
.card .im{height:96px;display:flex;align-items:center;justify-content:center;background:#f3f5f8;border-radius:7px;overflow:hidden}
.card img{max-width:100%;max-height:100%}
.card .nm{font-size:12px;margin-top:6px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.card .del{display:none;position:absolute;top:3px;right:3px;width:20px;height:20px;line-height:18px;border-radius:10px;background:#fff;border:1px solid #d7dbe2;color:#c0392b;font-size:13px}
.card:hover .del{display:block}
.card .ren{display:none;position:absolute;top:3px;left:3px;width:20px;height:20px;line-height:18px;border-radius:10px;background:#fff;border:1px solid #d7dbe2;color:#2f7be5;font-size:12px}
.card:hover .ren{display:block}
.sub{display:none;gap:6px;padding:8px 12px;background:#fff;border-bottom:1px solid #dde2ea;flex-wrap:wrap}
.sub button{border:1px solid #cfd5df;background:#fff;border-radius:16px;font-family:inherit;font-size:13px;color:#3c4654;padding:5px 14px;cursor:pointer}
.sub button.on{background:#1f66d1;border-color:#1f66d1;color:#fff;font-weight:bold}
.sec{grid-column:1/-1;font-size:12.5px;font-weight:bold;color:#4a5564;padding:2px 2px 0}
.empty{grid-column:1/-1;text-align:center;color:#8a93a1;font-size:13px;padding:40px 10px;line-height:1.8}
.foot{padding:6px 12px;font-size:11px;color:#8a93a1;background:#fff;border-top:1px solid #dde2ea;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
</style></head><body>
<div class="head"><img src="#{icon_data}"><b>소스 보관함</b><span class="sp"></span></div>
<div class="main">
  <div class="side">
    <div class="tabs" id="tabs"></div>
    <div class="add"><input id="newtab" placeholder="+ 새 탭 이름 (엔터)"></div>
  </div>
  <div class="right">
    <div class="bar"><input id="nm" placeholder="저장할 이름 (비워 두면 소스 이름)">
      <button class="btn pri" onclick="save()">선택한 소스 저장</button></div>
    <div class="sub" id="sub"></div>
    <div class="grid" id="grid"></div>
  </div>
</div>
<script>
var st={tabs:[],tab:'',items:[]},SUB={};
// 이름에 'N인치'와 '확산형/집중형'이 들어 있는 탭(다운라이트): 위에 인치 버튼을 가로로 두고, 고른 인치의 소스만 확산형 · 집중형으로 나눠 보여 준다
function inchOf(n){var m=String(n).match(/(\\d+)\\s*인치/);return m?m[1]:'';}
function beamOf(n){return /확산형/.test(n)?'확산형':(/집중형/.test(n)?'집중형':'');}
function shortName(n){var b=beamOf(n);if(!b)return n;var i=n.indexOf(b),rest=n.slice(i+b.length).trim(),front=n.slice(0,i).replace(/\\d+\\s*인치/,'').trim();return rest?(rest+' · '+front):front;}
// 이름이 '브랜드 … 가로x세로x높이'로 끝나는 소스(식탁 등): 위에 브랜드 버튼을 두고, 카드 아래에는 치수만 보여 준다
function dimOf(n){var m=String(n).match(/(\\d{2,5}\\s*[xX×]\\s*\\d{2,5}(\\s*[xX×]\\s*\\d{2,5})?)\\s*$/);return m?m[1].replace(/\\s+/g,''):'';}
function brandOf(n){return dimOf(n)?String(n).trim().split(/\\s+/)[0]:'';}
// 이름이 '브랜드 시리즈 [매립] 스위치|콘센트|8P …'인 소스(스위치 · 콘센트 탭): 위에 브랜드 버튼을 두고, 그 아래는 종류별로 묶어 보여 준다
function wireOf(n){var m=String(n).trim().match(/^(\\S+\\s+\\S+)\\s+(매립\\s+)?(스위치|콘센트|8P\\s*랜\\s*단자|8P)\\s*(.*)$/);if(!m)return null;
  var rest=m[4],form='',f=rest.match(/(국내형|유럽형)/);if(f){form=f[1];rest=rest.replace(f[1],'');}
  rest=rest.replace(/\\s+/g,' ').trim();var col='',c=rest.match(/(\\S+)$/);if(c&&!/(구|모듈|가로형)$/.test(c[1])){col=c[1];rest=rest.slice(0,c.index).trim();}
  return {brand:m[1],kind:m[3].replace(/\\s+/g,' '),form:form,col:col,label:rest};}
function el(id){return document.getElementById(id);}
function esc(s){return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;');}
function render(s){
  st=s;
  var h='';
  s.tabs.forEach(function(t,i){
    h+='<div class="tab'+(t.name==s.tab?' on':'')+'" data-i="'+i+'"><span class="nm">'+esc(t.name)+'</span><span class="ct">'+t.count+'</span>'+
       '<span class="ed" data-a="ren" title="이름 바꾸기">✎</span><span class="ed" data-a="del" title="탭 지우기">×</span></div>';
  });
  el('tabs').innerHTML=h;
  Array.prototype.forEach.call(el('tabs').children,function(d){
    d.onclick=function(e){
      var t=st.tabs[+d.getAttribute('data-i')].name,a=e.target.getAttribute('data-a');
      if(a=='del'){sketchup.del_tab(t);}
      else if(a=='ren'){rename(d,t);}
      else{delete SUB[t];sketchup.select_tab(t);}          // 왼쪽 탭을 누르면 그 탭의 첫 화면(인치 고르기)부터
    };
  });
  var g='';
  if(!s.items.length){
    g='<div class="empty">이 탭은 아직 비어 있습니다.<br>모델에서 소스(그룹·컴포넌트)를 한 번 클릭해 선택한 뒤<br><b>선택한 소스 저장</b>을 누르세요.</div>';
  }
  var inches=[],hasBeam=false;
  s.items.forEach(function(it){var q=inchOf(it.name);if(q&&inches.indexOf(q)<0)inches.push(q);if(beamOf(it.name))hasBeam=true;});
  inches.sort(function(a,b){return a-b;});
  var grouped=hasBeam&&inches.length>=2,sub=el('sub');
  var brands=[];s.items.forEach(function(it){var b=brandOf(it.name);if(b&&brands.indexOf(b)<0)brands.push(b);});
  function card(it,i,label){
    return '<div class="card" data-i="'+i+'" title="'+esc(it.name)+' — 누르면 모델에 넣습니다"><span class="ren" data-a="ren" title="이름 바꾸기">✎</span><span class="del" data-a="del" title="지우기">×</span>'+
       '<div class="im">'+(it.img?'<img src="'+it.img+'">':'')+'</div><div class="nm">'+esc(label)+'</div></div>';
  }
  if(grouped){
    var cur=SUB[s.tab];if(inches.indexOf(cur)<0){cur='';}
    var sh='';inches.forEach(function(q){sh+='<button data-q="'+q+'" class="'+(q==cur?'on':'')+'">'+q+'인치</button>';});
    sub.innerHTML=sh;sub.style.display='flex';
    Array.prototype.forEach.call(sub.children,function(bt){bt.onclick=function(){SUB[st.tab]=bt.getAttribute('data-q');render(st);};});
    if(!cur){      // 탭을 처음 누르면: 인치를 고르는 큰 버튼들만 보여 준다. 하나를 누르면 그 인치의 확산형 · 집중형이 뜬다
      inches.forEach(function(q){var n=0;s.items.forEach(function(it){if(inchOf(it.name)==q)n++;});
        g+='<div class="card pick" data-q="'+q+'" title="'+q+'인치 보기"><div class="im" style="font-size:24px;font-weight:bold;color:#1f66d1">'+q+'인치</div><div class="nm">'+n+'개</div></div>';});
    }else{
      ['확산형','집중형',''].forEach(function(bm){
        var part='';
        s.items.forEach(function(it,i){if(inchOf(it.name)==cur&&beamOf(it.name)==bm)part+=card(it,i,shortName(it.name));});
        if(part)g+='<div class="sec">'+(bm||'그 밖')+'</div>'+part;
      });
    }
  }else if(s.items.some(function(it){return wireOf(it.name);})){
    var wb=[];s.items.forEach(function(it){var w=wireOf(it.name),b=w?w.brand:'그 밖';if(wb.indexOf(b)<0)wb.push(b);});
    var cw=SUB[s.tab];if(wb.indexOf(cw)<0){cw=wb[0];}
    var wh='';wb.forEach(function(q){wh+='<button data-q="'+esc(q)+'" class="'+(q==cw?'on':'')+'">'+esc(q)+'</button>';});
    sub.innerHTML=wh;sub.style.display='flex';
    Array.prototype.forEach.call(sub.children,function(bt){bt.onclick=function(){SUB[st.tab]=bt.getAttribute('data-q');render(st);};});
    var cols=[];s.items.forEach(function(it){var w=wireOf(it.name);if(w&&w.brand==cw&&w.col&&cols.indexOf(w.col)<0)cols.push(w.col);});
    var multi=cols.length>1,secs=[],by={};
    s.items.forEach(function(it,i){var w=wireOf(it.name);if((w?w.brand:'그 밖')!=cw)return;
      var key=w?(w.kind+(w.form?' · '+w.form:'')+(multi&&w.col?' · '+w.col:'')):'';
      var lab=w?((w.label+(multi?'':' '+w.col)).trim()||w.kind):it.name;
      if(!by[key]){by[key]=[];secs.push(key);}by[key].push(card(it,i,lab));});
    secs.forEach(function(k){g+=(k?'<div class="sec">'+esc(k)+'</div>':'')+by[k].join('');});
  }else if(brands.length){
    var other=false;s.items.forEach(function(it){if(!brandOf(it.name))other=true;});
    var bl=brands.slice();if(other)bl.push('그 밖');
    var cb=SUB[s.tab];if(bl.indexOf(cb)<0){cb=bl[0];}
    var bh='';bl.forEach(function(q){bh+='<button data-q="'+esc(q)+'" class="'+(q==cb?'on':'')+'">'+esc(q)+'</button>';});
    sub.innerHTML=bh;sub.style.display='flex';
    Array.prototype.forEach.call(sub.children,function(bt){bt.onclick=function(){SUB[st.tab]=bt.getAttribute('data-q');render(st);};});
    var ord=[];s.items.forEach(function(it,i){var b=brandOf(it.name);if((b||'그 밖')==cb)ord.push([parseInt(dimOf(it.name),10)||0,i,b]);});
    ord.sort(function(p,q){return p[0]-q[0]||p[1]-q[1];});          // 작은 치수부터
    ord.forEach(function(o){var it=s.items[o[1]];g+=card(it,o[1],o[2]?dimOf(it.name):it.name);});
  }else{
    // 탭 안에서 제품 회사별로 나눈다 (회사가 둘 이상일 때)
    var cl=[];s.items.forEach(function(it){var c=it.co||'그 밖';if(cl.indexOf(c)<0)cl.push(c);});
    if(cl.indexOf('그 밖')>=0){cl.splice(cl.indexOf('그 밖'),1);cl.push('그 밖');}
    if(cl.length>=2){
      var cc=SUB[s.tab];if(cl.indexOf(cc)<0){cc='';}
      var chh='<button data-q="" class="'+(cc==''?'on':'')+'">전체</button>';
      cl.forEach(function(q){chh+='<button data-q="'+esc(q)+'" class="'+(q==cc?'on':'')+'">'+esc(q)+'</button>';});
      sub.innerHTML=chh;sub.style.display='flex';
      Array.prototype.forEach.call(sub.children,function(bt){bt.onclick=function(){SUB[st.tab]=bt.getAttribute('data-q');render(st);};});
      s.items.forEach(function(it,i){if(!cc||(it.co||'그 밖')==cc)g+=card(it,i,it.name);});
    }else{
      sub.style.display='none';sub.innerHTML='';
      s.items.forEach(function(it,i){g+=card(it,i,it.name);});
    }
  }
  el('grid').innerHTML=g;
  Array.prototype.forEach.call(el('grid').querySelectorAll('.card'),function(d){
    d.onclick=function(e){
      var pq=d.getAttribute('data-q');if(pq){SUB[st.tab]=pq;render(st);return;}
      var n=st.items[+d.getAttribute('data-i')].name;
      var a=e.target.getAttribute('data-a');
      if(a=='del'){sketchup.del_item(st.tab,n);}else if(a=='ren'){renameItem(d,n);}else{sketchup.place(st.tab,n);}
    };
  });
}
function rename(d,old){
  var sp=d.querySelector('.nm'),inp=document.createElement('input');
  inp.value=old;inp.style.cssText='width:100%;font:inherit;border:1px solid #2f7be5;border-radius:5px;padding:1px 4px;color:#1f2733';
  sp.innerHTML='';sp.appendChild(inp);inp.focus();inp.select();
  inp.onclick=function(e){e.stopPropagation();};
  inp.onkeydown=function(e){e.stopPropagation();if(e.key=='Enter'){sketchup.ren_tab(old,inp.value);}if(e.key=='Escape'){render(st);}};
  inp.onblur=function(){render(st);};
}
function renameItem(d,old){
  var sp=d.querySelector('.nm'),inp=document.createElement('input');
  inp.value=old;inp.style.cssText='width:100%;font:inherit;border:1px solid #2f7be5;border-radius:5px;padding:1px 4px;color:#1f2733';
  sp.innerHTML='';sp.style.overflow='visible';sp.appendChild(inp);inp.focus();inp.select();
  inp.onclick=function(e){e.stopPropagation();};
  inp.onkeydown=function(e){e.stopPropagation();if(e.key=='Enter'){var v=inp.value;inp.onblur=null;if(v.trim()&&v!=old){sketchup.ren_item(st.tab,old,v);}else{render(st);}}if(e.key=='Escape'){inp.onblur=null;render(st);}};
  inp.onblur=function(){render(st);};
}
function save(){sketchup.save(st.tab,el('nm').value);el('nm').value='';}
el('newtab').addEventListener('keydown',function(e){if(e.key=='Enter'&&this.value.trim()){sketchup.add_tab(this.value);this.value='';}});
el('nm').addEventListener('keydown',function(e){if(e.key=='Enter'){save();}});
sketchup.ready();
</script></body></html>
      HTML
    end

    def self.push(tab = DabinLibrary.cur_tab)
      return unless @dlg && @dlg.visible?
      @dlg.execute_script("render(#{JSON.generate(DabinLibrary.state(tab))})")
    rescue StandardError => e
      DabinLibrary.log("화면 갱신 오류: #{e.class}: #{e.message}")
    end

    def self.show
      if @dlg && @dlg.visible?
        @dlg.bring_to_front
        return
      end
      DabinLibrary.fix_thumbs(Sketchup.active_model) if Sketchup.active_model          # 미리보기 그림이 예전 각도인 소스가 있으면 다시 찍는다
      @dlg = UI::HtmlDialog.new(dialog_title: '소스 보관함', preferences_key: 'DabinLibraryPanel',
                                width: 640, height: 580, resizable: true,
                                style: UI::HtmlDialog::STYLE_UTILITY)
      dlg = @dlg
      lib = DabinLibrary
      dlg.add_action_callback('ready') { |_c| push }
      dlg.add_action_callback('select_tab') do |_c, t|
        Sketchup.write_default(DICT, 'tab', lib.u8(t))
        push
      end
      dlg.add_action_callback('add_tab') do |_c, t|
        nm = lib.clean(t)
        unless nm.empty?
          FileUtils.mkdir_p(File.join(lib.root, nm))
          Sketchup.write_default(DICT, 'tab', nm)
        end
        push
      end
      dlg.add_action_callback('ren_tab') do |_c, old, nw|
        o = lib.u8(old); nm = lib.clean(nw)
        src = File.join(lib.root, o); dst = File.join(lib.root, nm)
        if nm.empty? || nm == o
          nil
        elsif File.exist?(dst)
          UI.messagebox("'#{nm}' 탭이 이미 있습니다.")
        elsif File.directory?(src)
          File.rename(src, dst)
          Sketchup.write_default(DICT, 'tab', nm) if lib.cur_tab == o || !lib.tabs.include?(lib.cur_tab)
        end
        push
      end
      dlg.add_action_callback('del_tab') do |_c, t|
        nm = lib.u8(t); dir = File.join(lib.root, nm)
        cnt = lib.items(nm).size
        msg = cnt.zero? ? "'#{nm}' 탭을 지울까요?" : "'#{nm}' 탭에 소스가 #{cnt}개 있습니다.\n탭과 그 안의 소스를 모두 지울까요? (되돌릴 수 없습니다)"
        if UI.messagebox(msg, MB_YESNO) == IDYES && File.directory?(dir)
          FileUtils.rm_rf(dir)
          lib.log("탭 지움: #{nm} (#{cnt}개)")
        end
        push
      end
      dlg.add_action_callback('save') do |_c, t, n|
        tab = lib.u8(t)
        push(tab) if lib.save_selection(tab, n)
      end
      dlg.add_action_callback('place') do |_c, t, n|
        lib.place(lib.u8(t), lib.u8(n))
        Sketchup.focus if Sketchup.respond_to?(:focus)          # 키보드를 스케치업으로 넘긴다 (탭 = 방향 바꾸기가 보관함 창이 아니라 넣기 도구로 가게)
      end
      dlg.add_action_callback('del_item') do |_c, t, n|
        tab = lib.u8(t); nm = lib.u8(n)
        if UI.messagebox("'#{nm}' 을(를) 보관함에서 지울까요? (되돌릴 수 없습니다)", MB_YESNO) == IDYES
          %w[skp png json].each do |ext|
            f = File.join(lib.root, tab, "#{nm}.#{ext}")
            File.delete(f) if File.exist?(f)
          end
          lib.log("소스 지움: #{tab}/#{nm}")
        end
        push(tab)
      end
      dlg.add_action_callback('ren_item') do |_c, t, old, nw|
        tab = lib.u8(t); from = lib.u8(old); to = lib.clean(lib.u8(nw))
        dir = File.join(lib.root, tab)
        if to.empty?
          UI.messagebox('이름에 쓸 수 있는 글자가 없습니다.')
        elsif to != from && File.exist?(File.join(dir, "#{to}.skp")) && to.downcase != from.downcase
          UI.messagebox("'#{to}' 이(가) 이 탭에 이미 있습니다.")
        elsif to != from && File.exist?(File.join(dir, "#{from}.skp"))
          begin
            %w[skp png json].each do |ext|
              a = File.join(dir, "#{from}.#{ext}")
              File.rename(a, File.join(dir, "#{to}.#{ext}")) if File.exist?(a)
            end
            lib.log("소스 이름 바꿈: #{tab}/#{from} → #{to}")
            lib.renamed(tab, from, to)
          rescue StandardError => e
            UI.messagebox("이름을 바꾸지 못했습니다.\n#{e.class}: #{e.message}")
          end
        end
        push(tab)
      end
      dlg.add_action_callback('open_folder') do |_c|
        UI.openURL('file:///' + File.join(lib.root, lib.cur_tab).tr('\\', '/'))
      end
      dlg.set_html(html)
      dlg.center
      dlg.show
    end
  end

  def self.start
    Panel.show
  rescue StandardError => e
    log("창 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
    UI.messagebox("보관함을 열지 못했습니다.\n#{e.class}: #{e.message}")
  end

  Place::Holes.boot

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('소스 보관함')
    cmd = UI::Command.new('소스 보관함 열기') { DabinLibrary.start }
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '소스 보관함'
    cmd.status_bar_text = '탭별로 모아 둔 소스를 불러오거나, 선택한 소스를 보관함에 저장합니다.'
    menu.add_item(cmd)
    # 다른 컴퓨터로 옮기거나 백업할 때만 쓰는 메뉴
    menu.add_item('보관 자리 열기 (백업·옮기기용)') { UI.openURL('file:///' + DabinLibrary.root.tr('\\', '/')) }
    tb = UI::Toolbar.new('소스 보관함')
    tb.add_item(cmd)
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

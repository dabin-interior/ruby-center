# encoding: UTF-8
# 다빈 걸레받이·몰딩: 종류·치수를 고른 뒤 벽과 바닥(또는 천장)이 만나는 선에 마우스를 올리면
# 좌우 끝(벽 모서리·문선·가구 등)을 인식해 미리보기를 보여주고, 클릭하면 만든다.
#   걸레받이(일자·라운드) : 벽과 바닥이 만나는 선
#   평몰딩     : 납작한 띠. 넓은 면이 천장에 붙는다
#   마이너스몰딩 : ㄱ자 단면. 긴 면이 천장에 붙고, 벽 쪽은 얇고 방 쪽 끝에 턱이 있다
#   (몰딩은 벽과 천장이 만나는 선, 천장이 없으면 벽 꼭대기 선에 넣는다)
# 모서리는 자동으로 45도로 맞물린다.
require 'sketchup.rb'

module DabinBaseboard
  DICT = 'DabinBaseboard' unless defined?(DICT)

  # 발자국 기록: 스케치업이 갑자기 꺼졌을 때 직전에 무엇을 하고 있었는지 알 수 있게, 굵직한 순간만 한 줄씩 적어 둔다 (마우스 이동마다 적지 않으므로 가볍다)
  def self.crumb(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    pth = File.join(dir, 'crumb.txt')
    File.delete(pth) if File.exist?(pth) && File.size(pth) > 200_000
    File.open(pth, 'a:UTF-8') { |f| f.puts("#{Time.now.strftime('%m-%d %H:%M:%S')} #{msg}") }
  rescue StandardError
    nil
  end

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  def self.types
    [%w[base 걸레받이], %w[flat 평몰딩], %w[minus 마이너스몰딩], %w[hmo 히든몰딩]]
  end

  def self.shapes
    %w[일자 라운드 히든]
  end

  # 히든 걸레받이: 벽 아래쪽이 석고보드 두께만큼 파이고 그 자리에 PVC 히든 몰딩이 들어간다 (벽에서 튀어나오지 않는다)
  def self.hidden?(ty = type, shp = shape)
    ty == 'base' && shp == '히든'
  end
  HIDDEN_DEF = [20.0, 9.5].freeze unless defined?(HIDDEN_DEF)      # [보이는 높이(10 단위), 파이는 깊이 = 석고보드 두께]
  HIDDEN_T = 1.0 unless defined?(HIDDEN_T)                          # PVC 히든 몰딩 두께 (mm)

  # 기본 치수 [세로, 가로] (mm)
  def self.defaults
    { 'base' => [80.0, 9.0], 'flat' => [12.0, 40.0], 'minus' => [15.0, 30.0], 'hmo' => [9.5, 10.0] }
  end

  # 몰딩 높이: 천장이 따로 없는 모델에서, 벽 꼭대기에서 이만큼(mm) 내려온 줄에 몰딩을 단다 (0 = 벽 꼭대기 줄)
  def self.drop
    v = Sketchup.read_default(DICT, 'drop', 0).to_f
    v.negative? ? 0.0 : v
  end

  def self.labels
    { 'base' => ['높이 (mm)', '두께 (mm)'],
      'flat' => ['두께 (아래로, mm)', '폭 (천장 쪽, mm)'],
      'minus' => ['턱 두께 (아래로, mm)', '긴 면 (천장 쪽, mm)'],
      'hmo' => ['파이는 깊이 (석고보드 두께, mm)', '홈 너비 (10 단위, mm)'] }
  end

  def self.type
    v = Sketchup.read_default(DICT, 'type', 'base').to_s
    types.any? { |a| a[0] == v } ? v : 'base'
  end

  # 마지막으로 쓴 몰딩 종류 (설정창에서 '몰딩'을 눌렀을 때 먼저 보여줄 것)
  def self.last_mould
    return type if type != 'base'
    v = Sketchup.read_default(DICT, 'mould_type', 'flat').to_s
    %w[flat minus hmo].include?(v) ? v : 'flat'
  end

  def self.type_name(ty = type)
    (types.find { |a| a[0] == ty } || types.first)[1]
  end

  def self.shape
    v = Sketchup.read_default(DICT, 'shape', '일자').to_s
    shapes.include?(v) ? v : '일자'
  end

  def self.keys(ty, shp = nil)
    return %w[h_height h_depth] if ty == 'base' && shp == '히든'
    ty == 'base' ? %w[height thick] : ["v2_#{ty}", "w2_#{ty}"]
  end

  # [세로, 가로] (mm)
  def self.dims(ty = type, shp = (ty == 'base' ? shape : nil))
    if hidden?(ty, shp)
      kv, kw = keys(ty, shp)
      v = Sketchup.read_default(DICT, kv, HIDDEN_DEF[0]).to_f
      w = Sketchup.read_default(DICT, kw, HIDDEN_DEF[1]).to_f
      v = HIDDEN_DEF[0] unless v > 0
      return [[(v / 10.0).round * 10.0, 10.0].max, w > 0 ? w : HIDDEN_DEF[1]]      # 높이는 10 단위
    end
    d = defaults[ty]
    kv, kw = keys(ty)
    v = Sketchup.read_default(DICT, kv, d[0]).to_f
    w = Sketchup.read_default(DICT, kw, d[1]).to_f
    w = [(w / 10.0).round * 10.0, 10.0].max if ty == 'hmo' && w > 0      # 히든몰딩 홈 너비는 10 단위
    [v > 0 ? v : d[0], w > 0 ? w : d[1]]
  end

  # 몰딩을 놓는 방향 (설정창 그림을 눌러 바꾼다)
  #   0 = 긴 면이 천장, 턱이 방 쪽   1 = 긴 면이 천장, 턱이 벽 쪽
  #   2 = 긴 면이 벽, 턱이 아래쪽    3 = 긴 면이 벽, 턱이 천장 쪽
  def self.orient(ty = type)
    return 0 if ty == 'base' || ty == 'hmo'
    v = Sketchup.read_default(DICT, "o_#{ty}", 0).to_i
    (0..3).cover?(v) ? v : 0
  end

  # 놓인 상태에서 [벽을 따라 세로로 차지하는 길이, 벽에서 튀어나오는 길이] (mm)
  def self.extent(ty = type)
    v, w = dims(ty)
    orient(ty) >= 2 ? [w, v] : [v, w]
  end

  def self.turn(pts, w, o)
    case o
    when 1 then pts.map { |x, y| [w - x, y] }
    when 2 then pts.map { |x, y| [y, x] }
    when 3 then pts.map { |x, y| [y, w - x] }
    else pts
    end
  end

  # 지금 설정창에서 고른 규격
  def self.cur_spec
    v, w = dims
    { ty: type, shape: shape, v: v, w: w, o: orient }
  end

  def self.spec_label(sp)
    nm = sp[:ty] == 'base' ? "걸레받이 #{sp[:shape]}" : type_name(sp[:ty])
    "#{nm} #{sp[:v].round}x#{sp[:w].round}"
  end

  def self.label
    v, w = dims
    nm = type == 'base' ? "걸레받이 #{shape}" : type_name
    "#{nm} #{v.round}×#{w.round}"
  end

  # 단면 (mm). x = 벽에서 튀어나오는 방향, y = 기준선(걸레받이는 바닥, 몰딩은 천장)에서 벽을 따라간 거리
  def self.profile(ty, shp, v, w, o = 0)
    pts = profile0(ty, shp, v, w)
    ty == 'base' ? pts : turn(pts, w, o)
  end

  # 히든 단면 (걸레받이 기준). x 가 음수 = 벽 속, y = 바닥에서 위로. v = 파인 높이, w = 파인 깊이
  def self.hid_pts(v, w)
        t = HIDDEN_T
        # 보내 주신 단면 그대로: 뒷날은 윗날 아래로 10 만 내려오고, 윗날은 벽면 앞으로 나와 세로 머리(위로 3, 아래로 1.5)로 끝난다
        fl = [10.0, v].min; hw = 1.5; hu = 3.0; dn = 1.5; r = 0.6
        pts = [[-w, v - fl], [-w + t, v - fl], [-w + t, v - t], [0.0, v - t], [0.0, v - t - dn]]
        (0..4).each do |i|
          a = -Math::PI / 2.0 + i * Math::PI / 8.0
          pts << [hw - r + r * Math.cos(a), v - t - dn + r + r * Math.sin(a)]
        end
        (0..4).each do |i|
          a = i * Math::PI / 8.0
          pts << [hw - r + r * Math.cos(a), v + hu - r + r * Math.sin(a)]
        end
        pts << [0.0, v + hu] << [0.0, v] << [-w, v]
        pts
  end

  def self.profile0(ty, shp, v, w)
    case ty
    when 'base'
      if shp == '히든'
        # ㄱ자 PVC 판: 파인 자리의 안쪽 면(x = -w)과 윗면(y = v)에 붙는다. x 가 음수 = 벽 속
        t = HIDDEN_T
        hid_pts(v, w)
      elsif shp == '라운드'
        # 곡선은 스케치업 원 48각 기준 (4분원 = 12칸)
        r = [w * 0.7, 8.0, v * 0.3].min
        pts = [[0.0, 0.0], [w, 0.0]]
        (0..12).each do |i|
          a = i * Math::PI / 24.0
          pts << [w - r + r * Math.cos(a), v - r + r * Math.sin(a)]
        end
        pts << [0.0, v]
        pts
      else
        [[0.0, 0.0], [w, 0.0], [w, v], [0.0, v]]
      end
    when 'hmo'
      # 히든몰딩: 히든 걸레받이 단면을 천장 쪽으로 눕힌 모양. 천장이 벽 옆으로 w 만큼, 위로 v 만큼 파이고 그 안에 들어간다
      hid_pts(w, v).map { |x, y| [y, x] }
    when 'minus'
      # ㄱ자: 긴 면(w)이 천장에 붙는다. 벽 쪽은 얇고(기본 8), 방 쪽 끝(기본 10)만 턱 두께(v, 기본 15)
      thin = v * 8.0 / 15.0
      foot = w / 3.0
      [[0.0, 0.0], [w, 0.0], [w, v], [w - foot, v], [w - foot, thin], [0.0, thin]]
    else
      [[0.0, 0.0], [w, 0.0], [w, v], [0.0, v]]
    end
  end

  # 덩어리 만들기용: [x, 위쪽 방향 높이] 반시계 방향. 몰딩은 천장에서 아래로 내려오므로 높이가 음수
  def self.profile_up(ty, shp, v, w, o = 0)
    sign = ty == 'base' ? 1.0 : -1.0
    pts = profile(ty, shp, v, w, o).map { |x, y| [x, y * sign] }
    area = 0.0
    pts.each_with_index do |a, i|
      b = pts[(i + 1) % pts.size]
      area += a[0] * b[1] - b[0] * a[1]
    end
    area < 0 ? pts.reverse : pts
  end

  # ---------------------------------------------------------------
  # 작은 벡터 계산 (인치 단위 실수)
  # ---------------------------------------------------------------
  module V
    def self.sub(a, b)
      [a.x.to_f - b.x.to_f, a.y.to_f - b.y.to_f, a.z.to_f - b.z.to_f]
    end

    def self.dot(a, b)
      a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
    end

    def self.norm(a)
      l = Math.sqrt(dot(a, a))
      l < 1.0e-9 ? nil : [a[0] / l, a[1] / l, a[2] / l]
    end

    def self.arr(v)
      [v.x.to_f, v.y.to_f, v.z.to_f]
    end

    def self.pt(o, *terms)
      x = o.x.to_f; y = o.y.to_f; z = o.z.to_f
      terms.each_slice(2) do |vec, s|
        x += vec[0] * s; y += vec[1] * s; z += vec[2] * s
      end
      Geom::Point3d.new(x, y, z)
    end
  end

  # ---------------------------------------------------------------
  # 벽과 바닥/천장이 만나는 선 찾기
  # 벽·바닥·천장이 서로 다른 객체(그룹)여도 되도록, 화면에서 닿는 면을 광선으로 읽는다.
  # ---------------------------------------------------------------
  # ---------------------------------------------------------------
  # 묶음: 서로 이어진 걸레받이(몰딩) 조각들을 한 그룹으로 모은다.
  #   묶음 그룹(표시 'run') 안에 조각 그룹(표시 'base' / 'mould')이 들어 있는 모양.
  #   조각은 그대로 따로 남으므로 도메선(45도로 만나는 선)은 그대로 보인다
  # ---------------------------------------------------------------
  module Runs
    MM = 1.0 / 25.4

    def self.kind_of(e)
      return nil unless e.respond_to?(:get_attribute)
      return 'base' if e.get_attribute(DICT, 'base')
      return 'mould' if e.get_attribute(DICT, 'mould')
      nil
    end

    def self.run?(e)
      e.is_a?(Sketchup::Group) && !e.get_attribute(DICT, 'run').nil?
    end

    # 조각이 들어 있는 묶음 그룹 (없으면 nil)
    def self.run_of(g)
      par = g.parent
      return nil unless par.is_a?(Sketchup::ComponentDefinition)
      par.instances.find { |i| i.valid? && i.get_attribute(DICT, 'run') }
    rescue StandardError
      nil
    end

    # 묶음까지 합친 조각의 놓인 자리
    def self.full_tr(g)
      r = run_of(g)
      r ? r.transformation * g.transformation : g.transformation
    end

    # 묶음까지 합친 조각의 차지한 범위
    def self.world_bounds(g, r = :find)
      r = run_of(g) if r == :find
      bb = g.bounds
      return bb unless r
      tr = r.transformation
      return bb if tr.identity?
      nb = Geom::BoundingBox.new
      8.times { |i| nb.add(bb.corner(i).transform(tr)) }
      nb
    end

    # 지금 작업 중인 곳에 있는 조각 전부. [[조각, 묶음 또는 nil], ...]
    def self.all(ents, kind)
      out = []
      ents.each do |e|
        next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        if kind_of(e) == kind
          out << [e, nil]
        elsif run?(e)
          e.entities.each do |c|
            next unless c.is_a?(Sketchup::Group) || c.is_a?(Sketchup::ComponentInstance)
            out << [c, e] if kind_of(c) == kind
          end
        end
      end
      out
    end

    # 이어졌는지 따질 때 쓰는 조각 정보: 벽선 위의 양 끝, 높이, 두께, 차지한 범위
    def self.info(g, r)
      bb = world_bounds(g, r)
      h = { lo: [bb.min.x.to_f, bb.min.y.to_f, bb.min.z.to_f], hi: [bb.max.x.to_f, bb.max.y.to_f, bb.max.z.to_f] }
      sv = g.get_attribute(DICT, 'seg')
      w = g.get_attribute(DICT, 'sp_w').to_f
      if sv.is_a?(Array) && sv.size == 9 && w > 0
        tr = r ? r.transformation * g.transformation : g.transformation
        e = [7, 8].map { |i| Geom::Point3d.new(sv[0] + sv[3] * sv[i], sv[1] + sv[4] * sv[i], sv[2]).transform(tr) }
        h[:a] = [e[0].x.to_f, e[0].y.to_f]
        h[:b] = [e[1].x.to_f, e[1].y.to_f]
        h[:z] = e[0].z.to_f
        h[:w] = w * MM
      end
      h
    end

    # 점 p 에서 선분 a-b 까지의 거리 (위에서 내려다본 평면)
    def self.seg_dist(p, a, b)
      dx = b[0] - a[0]; dy = b[1] - a[1]
      l2 = dx * dx + dy * dy
      k = l2 < 1.0e-12 ? 0.0 : ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2
      k = [[k, 0.0].max, 1.0].min
      Math.sqrt((p[0] - a[0] - dx * k)**2 + (p[1] - a[1] - dy * k)**2)
    end

    # 두 조각이 이어져 있는지. 치수 정보가 있으면 한쪽 끝이 상대 조각에 닿는지로, 없으면 차지한 범위가 맞닿는지로 본다
    def self.touch?(p, q)
      return false unless p && q
      if p[:a] && q[:a]
        return false if (p[:z] - q[:z]).abs > 80.0 * MM
        d = [seg_dist(p[:a], q[:a], q[:b]), seg_dist(p[:b], q[:a], q[:b]),
             seg_dist(q[:a], p[:a], p[:b]), seg_dist(q[:b], p[:a], p[:b])].min
        return d <= [p[:w], q[:w]].max + 3.0 * MM
      end
      tol = 2.0 * MM
      (0..2).all? { |i| p[:lo][i] <= q[:hi][i] + tol && q[:lo][i] <= p[:hi][i] + tol }
    end

    # 색은 묶음에만 둔다: 조각에는 색을 넣지 않아서, 묶음을 한 번 칠하면 이어진 걸레받이(몰딩)가 한꺼번에 칠해진다
    DEFAULT_MATS = { 'base' => '다빈_걸레받이', 'mould' => '다빈_몰딩' }.freeze unless defined?(DEFAULT_MATS)

    def self.default_mat?(m)
      m && DEFAULT_MATS.values.include?(m.name.to_s) ? true : false
    end

    def self.default_mat(model, kind)
      nm = DEFAULT_MATS[kind.to_s] || DEFAULT_MATS['base']
      m = model.materials[nm]
      unless m
        m = model.materials.add(nm)
        m.color = Sketchup::Color.new(245, 245, 242)
      end
      m
    end

    # 조각을 묶음 안으로 옮긴다 (같은 자리에 다시 놓고 원래 것은 지운다)
    def self.move(target, g, r)
      wt = r ? r.transformation * g.transformation : g.transformation
      c = target.entities.add_instance(g.definition, target.transformation.inverse * wt)
      c.name = g.name.to_s
      c.material = default_mat?(g.material) ? nil : g.material          # 기본 색은 조각에 두지 않는다 (묶음 색을 따른다)
      c.layer = g.layer
      (g.attribute_dictionaries || []).each do |d|
        d.each_pair { |k, v| c.set_attribute(d.name, k, v) }
      end
      g.erase!
      c
    end

    # 방금 넣은 조각들과, 거기에 이어진 조각들을 한 묶음으로 만든다
    def self.join(model, fresh)
      fresh = fresh.select { |g| g && g.valid? }
      return 0 if fresh.empty?
      kind = kind_of(fresh.first)
      ents = model.active_entities
      items = all(ents, kind)
      infos = {}
      items.each { |g, r| infos[g] = info(g, r) }
      member = {}
      fresh.each { |g| member[g] = true }
      queue = fresh.dup
      until queue.empty?
        cur = queue.shift
        items.each do |g, r|
          next if member[g]
          next unless touch?(infos[cur], infos[g])
          (r ? items.select { |_, rr| rr == r }.map(&:first) : [g]).each do |x|
            next if member[x]
            member[x] = true
            queue << x
          end
        end
      end
      runs = items.select { |g, r| member[g] && r }.map(&:last).uniq
      target = runs.first
      unless target
        target = ents.add_group
        target.set_attribute(DICT, 'run', kind)
        lname = DabinBaseboard.wood? ? '목공' : (kind == 'base' ? '걸레받이' : '몰딩')          # 목공으로 넣는 것은 목공 태그로
        target.layer = model.layers[lname] || model.layers.add(lname)
      end
      n = 0
      items.each do |g, r|
        next unless member[g]
        n += 1
        next if r == target
        move(target, g, r)
      end
      runs.each do |r|
        next if r == target || !r.valid?
        r.erase! if r.entities.count.zero?
      end
      target.name = "#{kind == 'base' ? '걸레받이' : '몰딩'} 묶음"
      # 색 없이 둔다: 조각·묶음에 남아 있는 기본 색(다빈_걸레받이 · 다빈_몰딩)은 벗긴다 → 묶음을 한 번 칠하면 다 칠해진다
      target.entities.grep(Sketchup::Group).each { |c| c.material = nil if default_mat?(c.material) }
      target.material = nil if default_mat?(target.material)
      n
    end
  end

  module Finder
    MM = 1.0 / 25.4
    UP = [0.0, 0.0, 1.0].freeze

    def self.own_path?(path)
      (path || []).any? do |e|
        e.respond_to?(:get_attribute) && (e.get_attribute(DICT, 'base') || e.get_attribute(DICT, 'mould'))
      end
    end

    def self.skip_path?(path)
      return true if own_path?(path)
      (path || []).any? do |e|
        next false unless e.respond_to?(:get_attribute)
        e.get_attribute('DabinDoorFit', 'door') || e.get_attribute('DabinJungmun', 'door')
      end
    end

    def self.wnormal(face, tr)
      V.norm(V.arr(face.normal.transform(tr)))
    end

    # 광선을 쏴서 처음 닿는 면. pass_own: 이미 넣은 걸레받이·몰딩은 없는 것처럼 통과
    def self.hit(model, org, dir, pass_own = true)
      vec = Geom::Vector3d.new(dir[0], dir[1], dir[2])
      from = org
      r = nil
      12.times do
        r = model.raytest([from, vec])
        return nil unless r
        break unless pass_own && own_path?(r[1])
        from = V.pt(r[0], dir, 0.2 * MM)
        r = nil
      end
      return nil unless r
      path = r[1] || []
      leaf = path.last
      tr = Geom::Transformation.new
      path[0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
      { pt: r[0], path: path, face: (leaf.is_a?(Sketchup::Face) ? leaf : nil), tr: tr,
        dist: r[0].distance(org).to_f }
    end

    def self.line_pt(base, u, n, s, off, z)
      Geom::Point3d.new(base.x.to_f + u[0] * s + n[0] * off, base.y.to_f + u[1] * s + n[1] * off, z)
    end

    # 벽면을 높이 zq에서 가로로 잘랐을 때, sc가 들어 있는 구간 [시작, 끝] (문 구멍 등은 빠진다)
    def self.interval(face, tr, base, u, zq, sc, whole = false)
      xs = []
      face.loops.each do |lp|
        pts = lp.vertices.map { |v| v.position.transform(tr) }
        pts.each_with_index do |a, i|
          b = pts[(i + 1) % pts.size]
          da = a.z.to_f - zq; db = b.z.to_f - zq
          next unless (da < 0) != (db < 0)
          k = da / (da - db)
          x = a.x.to_f + (b.x.to_f - a.x.to_f) * k
          y = a.y.to_f + (b.y.to_f - a.y.to_f) * k
          xs << (x - base.x.to_f) * u[0] + (y - base.y.to_f) * u[1]
        end
      end
      xs.sort!
      return [xs.first, xs.last] if whole && xs.size >= 2
      xs.each_slice(2) do |a, b|
        next unless b
        return [a, b] if a <= sc + 1.0 * MM && b >= sc - 1.0 * MM
      end
      nil
    end

    # sp 위치에 같은 평면의 벽면이 있으면 돌려준다
    def self.coplanar_at(model, base, u, n, zq, sp)
      hh = hit(model, line_pt(base, u, n, sp, 20.0 * MM, zq), [-n[0], -n[1], 0.0])
      return nil unless hh && hh[:face] && (hh[:dist] - 20.0 * MM).abs < 0.5 * MM
      return nil if skip_path?(hh[:path])
      fn = wnormal(hh[:face], hh[:tr])
      return nil unless fn && fn[2].abs < 0.05 && V.dot(fn, n).abs > 0.999
      hh
    end

    # 같은 평면으로 이어진 다른 벽면(나뉜 면·옆에 붙은 다른 객체)까지 끝을 늘린다.
    # through(통과): 창·문 구멍으로 벽이 끊겨도 6m 안에 같은 평면의 벽이 다시 나오면 건너뛰어 잇는다
    def self.extend_end(model, base, u, n, zq, s_e, dir, through = false)
      20.times do
        sp = s_e + dir * 3.0 * MM
        hh = coplanar_at(model, base, u, n, zq, sp)
        if hh.nil? && through
          (1..60).each do |i|
            sp = s_e + dir * i * 100.0 * MM
            hh = coplanar_at(model, base, u, n, zq, sp)
            break if hh
          end
        end
        break unless hh
        iv = interval(hh[:face], hh[:tr], base, u, zq, sp, through)
        break unless iv
        ns = dir > 0 ? iv[1] : iv[0]
        break if (ns - s_e) * dir < 1.0 * MM
        s_e = ns
      end
      s_e
    end

    # 통과 모드: 샤시 틀·문선 같은 것은 지나치고, 진짜 옆 벽에서만 멈춘다
    def self.wall_stop(model, base, u, n, zr, dir, t)
      d = [dir * u[0], dir * u[1], 0.0]
      from = line_pt(base, u, n, 0.0, t / 2.0, zr)
      30.times do
        o = hit(model, from, d)
        return nil unless o
        obs = V.dot(V.sub(o[:pt], base), u)
        return o if wall_like?(model, base, u, n, zr, obs, dir, o, t)
        from = V.pt(o[:pt], d, 1.0 * MM)
      end
      nil
    end

    # 막은 것이 '옆 벽'인지 (문선·얇은 것은 아님).
    # 막힌 자리 바로 앞(5mm)에서, 방 안쪽으로 더 들어간 깊이에서도 같은 자리에 벽이 있으면 벽으로 본다.
    # (멀리 마우스 자리에서 쏘면 중간에 튀어나온 샤시 틀 같은 것에 먼저 걸려서 틀린다)
    def self.wall_like?(model, base, u, n, zr, obs, dir, o, t)
      return false if skip_path?(o[:path])
      return false unless o[:face]
      fn = wnormal(o[:face], o[:tr])
      return false unless fn && fn[2].abs < 0.05 && V.dot(fn, u).abs > 0.9
      away = zr > base.z.to_f ? 150.0 * MM : -150.0 * MM
      full = [zr, zr + away].any? do |zz|
        [t + 100.0 * MM, t + 30.0 * MM].any? do |depth|
          o2 = hit(model, line_pt(base, u, n, obs - dir * 5.0 * MM, depth, zz), [dir * u[0], dir * u[1], 0.0])
          o2 && (o2[:dist] - 5.0 * MM).abs < 2.0 * MM
        end
      end
      return true if full
      # 짧은 턱(ㄹ자): 막은 면은 얕지만, 그 너머로 벽이 15mm 이상 앞으로 나와서 나란히 이어진다
      deep = t + 100.0 * MM
      j = hit(model, line_pt(base, u, n, obs + dir * 20.0 * MM, deep, zr), [-n[0], -n[1], 0.0])
      return false unless j && j[:face] && !skip_path?(j[:path])
      jn = wnormal(j[:face], j[:tr])
      return false unless jn && jn[2].abs < 0.05 && V.dot(jn, n).abs > 0.99
      step_out = deep - j[:dist]
      step_out >= 15.0 * MM && step_out < deep - 1.0 * MM
    end

    def self.mmr(v)
      (v * 25.4).round(1)
    end

    # 끝 처리. [끝 위치, 종류, 진단 글] — :inner 안쪽 모서리(45도), :outer 바깥 모서리(45도), :flat 직각으로 끝
    def self.resolve(model, base, u, n, zq, zr, s_e, dir, o, t)
      note = 'o=없음'
      if o
        obs = V.dot(V.sub(o[:pt], base), u)
        gap = (obs - s_e) * dir
        note = "막힘 gap=#{mmr(gap)} 면=#{o[:face] ? 'O' : 'X'} 내것=#{own_path?(o[:path])}"
        if gap <= t + 1.0 * MM
          wl = wall_like?(model, base, u, n, zr, obs, dir, o, t)
          note += " 벽=#{wl}"
          return [obs, :inner, note] if wl
          return [gap < 0 ? obs : s_e, :flat, note]
        end
      end
      # 벽이 여기서 뒤로 꺾이는지 (꺾이는 면이 있어야 바깥 모서리)
      # (꺾인 면이 30mm보다 짧은 작은 돌출부도 찾도록, 깊이 30에서 못 찾으면 10에서 한 번 더 본다)
      back = nil
      [30.0, 10.0].each do |dep|
        org = line_pt(base, u, n, s_e + dir * 2.0 * MM, -dep * MM, zq)
        back = hit(model, org, [-dir * u[0], -dir * u[1], 0.0], false)
        break if back && back[:dist] < 6.0 * MM
      end
      note += " 꺾임=#{back ? mmr(back[:dist]) : '없음'}"
      return [s_e, :flat, note] unless back && back[:dist] < 6.0 * MM
      # 벽이 꺾이면 바깥 모서리로 돌아 나간다. (꺾인 면이 30mm처럼 짧은 턱이어도 마찬가지.
      # 문선이 있는 문은 위에서 문선에 막혀 직각으로 끝난다)
      [s_e, :outer, note]
    end

    # 이미 넣어 둔, 가로질러 가는 걸레받이(몰딩)에 닿는지. 닿으면 [들어간 자리, 빠져나온 자리]
    # 벽이 없는 자리(샤시가 모서리까지 찬 곳)에서도 먼저 넣은 것에 45도로 맞물리게 하려는 것
    def self.own_corner(model, base, u, n, z0, floor, dir, w)
      zz = floor ? z0 + 2.0 * MM : z0 - 2.0 * MM
      d = [dir * u[0], dir * u[1], 0.0]
      from = line_pt(base, u, n, 0.0, w / 2.0, zz)
      r = nil
      30.times do
        r = hit(model, from, d, false)
        return nil unless r
        break if own_path?(r[:path])
        # 내 것이 아니면(튀어나온 샤시 틀 등) 지나쳐서 계속 찾는다. 6m 넘게는 안 찾는다
        return nil if V.dot(V.sub(r[:pt], base), u).abs > 6000.0 * MM
        from = V.pt(r[:pt], d, 0.5 * MM)
        r = nil
      end
      return nil unless r
      g = r[:path].find { |e| e.respond_to?(:get_attribute) && (e.get_attribute(DICT, 'base') || e.get_attribute(DICT, 'mould')) }
      s_in = V.dot(V.sub(r[:pt], base), u)
      # 빠져나오는 자리: 그 조각의 뒷면. 뒷면이 벽과 딱 붙어 있으면 광선이 벽 면으로 잡힐 수 있으므로,
      # 그 조각의 면이 더 안 잡히면 바로 다음에 닿은 면(벽)을 뒷면 자리로 본다
      last = nil
      other = nil
      cur = r[:pt]
      30.times do
        h2 = hit(model, V.pt(cur, d, 0.2 * MM), d, false)
        break unless h2
        break if h2[:pt].distance(r[:pt]).to_f > 150.0 * MM
        cur = h2[:pt]
        if h2[:path].include?(g)
          last = h2[:pt]
        elsif other.nil?
          other = h2[:pt]
        end
      end
      last ||= other
      return nil unless last
      s_out = V.dot(V.sub(last, base), u)
      # 길게 지나가면 같은 벽에 나란히 놓인 것이므로 모서리 상대가 아니다
      return nil if (s_out - s_in) * dir > 150.0 * MM || (s_out - s_in) * dir < 0.5 * MM
      [s_in, s_out, g]
    rescue StandardError
      nil
    end

    def self.own_of(path)
      (path || []).find { |e| e.respond_to?(:get_attribute) && (e.get_attribute(DICT, 'base') || e.get_attribute(DICT, 'mould')) }
    end

    # 바깥 모서리 너머, 꺾인 면에 이미 놓여 있는 조각
    def self.outer_partner(model, base, u, n, z0, floor, s_e, dir, w)
      zz = floor ? z0 + 2.0 * MM : z0 - 2.0 * MM
      far = w + 60.0 * MM
      r = hit(model, line_pt(base, u, n, s_e + dir * far, -5.0 * MM, zz), [-dir * u[0], -dir * u[1], 0.0], false)
      return nil unless r && own_path?(r[:path]) && r[:dist] < far + 1.0 * MM
      own_of(r[:path])
    rescue StandardError
      nil
    end

    # 조각 끝(안쪽 모서리)에 가로질러 놓여 있는 조각
    def self.crossing_at(model, a, u, n, z0, floor, s_end, dir, w, len)
      zz = floor ? z0 + 2.0 * MM : z0 - 2.0 * MM
      # 턱이 몰딩 폭보다 짧으면(예: 턱 28, 몰딩 30) 가까운 자리는 상대 조각 속이라 못 찾는다.
      # 그럴 때는 상대 조각 바깥(폭 + 40)에서 한 번 더 찾는다
      [[len * 0.5, w + 40.0 * MM].min, w + 40.0 * MM].uniq.each do |back|
        r = hit(model, line_pt(a, u, n, s_end - dir * back, w / 2.0, zz), [dir * u[0], dir * u[1], 0.0], false)
        next unless r && own_path?(r[:path]) && r[:dist] < back + 1.0 * MM
        return own_of(r[:path])
      end
      nil
    rescue StandardError
      nil
    end

    # 상대 조각의 어느 끝이 이 모서리(pt)에 닿아 있는지. 0/1 = 그 끝, nil = 끝이 아님(중간을 지나감),
    # :unknown = 예전에 넣어 정보가 없는 조각
    def self.partner_end(g, pt)
      sv = g.get_attribute(DICT, 'seg')
      return :unknown unless sv.is_a?(Array) && sv.size == 9
      tr = Runs.full_tr(g)
      ds = [7, 8].map do |i|
        q = Geom::Point3d.new(sv[0] + sv[3] * sv[i], sv[1] + sv[4] * sv[i], sv[2]).transform(tr)
        Math.sqrt((q.x.to_f - pt.x.to_f)**2 + (q.y.to_f - pt.y.to_f)**2)
      end
      return nil if ds.min > 400.0 * MM
      ds[0] <= ds[1] ? 0 : 1
    rescue StandardError
      :unknown
    end

    # 바깥 모서리에서 꺾인 면이 짧은 턱(400 이하)이고 그 끝이 다시 벽이면, 그 턱에 들어갈 조각을 돌려준다.
    # (ㄹ자로 꺾인 벽에서 짧은 면을 따로 누르지 않아도 이어지게)
    def self.short_return(model, base, u, n, z0, zr, s_e, dir, w)
      n2 = [dir * u[0], dir * u[1], 0.0]
      back = [-n[0], -n[1], 0.0]
      o = hit(model, line_pt(base, u, n, s_e + dir * w / 2.0, 1.0 * MM, zr), back)
      return nil unless o
      len = o[:dist] - 1.0 * MM
      return nil if len < 2.0 * MM || len > 400.0 * MM
      # 그 구간에 턱 면(벽)이 실제로 이어져 있는지
      [len * 0.5, len - 2.0 * MM].each do |dd|
        hh = hit(model, line_pt(base, u, n, s_e + dir * 20.0 * MM, -dd, zr), [-dir * u[0], -dir * u[1], 0.0], false)
        return nil unless hh && (hh[:dist] - 20.0 * MM).abs < 1.0 * MM
      end
      # 턱 끝을 막은 것이 벽이면 45도, 아니면(샤시 틀 등) 직각
      fn = o[:face] ? wnormal(o[:face], o[:tr]) : nil
      wallish = !fn.nil? && fn[2].abs < 0.05 && V.dot(fn, n).abs > 0.9 && !skip_path?(o[:path])
      if wallish
        o2 = hit(model, line_pt(base, u, n, s_e + dir * (w + 100.0 * MM), -(len - 5.0 * MM), zr), back)
        wallish = !o2.nil? && (o2[:dist] - 5.0 * MM).abs < 2.0 * MM
      end
      kfar = wallish ? :inner : :flat
      c = line_pt(base, u, n, s_e, 0.0, z0)
      u2 = [-n2[1], n2[0], 0.0]
      if V.dot(back, u2) > 0
        { a: c, u: u2, n: n2, s0: 0.0, s1: len, k0: :outer, k1: kfar }
      else
        { a: c, u: u2, n: n2, s0: -len, s1: 0.0, k0: kfar, k1: :outer }
      end
    rescue StandardError
      nil
    end

    # 그 자리 바로 위에 같은 높이(z0)의 천장이 있는지
    def self.ceil_at?(model, base, u, n, z0, s, w)
      hh = hit(model, line_pt(base, u, n, s, w / 2.0, z0 - 5.0 * MM), UP, false)
      return false unless hh
      own_path?(hh[:path]) || (hh[:pt].z.to_f - z0).abs < 2.0 * MM
    end

    # 천장 높이가 바뀌는 곳(커튼박스·단천장·우물천장 턱)을 찾는다. 바뀌는 곳이 없으면 s_to 그대로
    def self.ceil_limit(model, base, u, n, z0, w, s_to, dir)
      return s_to unless ceil_at?(model, base, u, n, z0, 0.0, w)
      ok = 0.0
      bad = nil
      step = 200.0 * MM
      s = 0.0
      loop do
        s += dir * step
        s = s_to - dir * 2.0 * MM if (s_to - s) * dir < 2.0 * MM
        if ceil_at?(model, base, u, n, z0, s, w)
          ok = s
        else
          bad = s
          break
        end
        break if (s_to - s) * dir <= 2.5 * MM
      end
      return s_to unless bad
      10.times do
        mid = (ok + bad) / 2.0
        if ceil_at?(model, base, u, n, z0, mid, w)
          ok = mid
        else
          bad = mid
        end
      end
      ok
    end

    # 위아래로 쏜 광선이 이미 넣은 걸레받이(몰딩)에 닿았으면, 그것이 붙어 있는 바닥(천장) 높이를 돌려준다
    def self.own_z(h, floor)
      own = (h[:path] || []).find { |e| e.respond_to?(:get_attribute) && (e.get_attribute(DICT, 'base') || e.get_attribute(DICT, 'mould')) }
      return h[:pt].z.to_f unless own
      bb = Runs.world_bounds(own)
      floor ? bb.min.z.to_f : bb.max.z.to_f
    end

    # 이미 넣은 걸레받이(몰딩)가 차지한 높이. 훑는 광선이 그 속을 지나가면 벽과 겹친 면 때문에
    # 벽을 놓치므로, 그보다 살짝 위(몰딩은 아래)에서 훑는다
    def self.own_height(model, z0, floor)
      h = 0.0
      Runs.all(model.active_entities, floor ? 'base' : 'mould').each do |e, run|
        bb = Runs.world_bounds(e, run)
        if floor
          next if (bb.min.z.to_f - z0).abs > 50.0 * MM
          h = [h, bb.max.z.to_f - z0].max
        else
          next if (bb.max.z.to_f - z0).abs > 50.0 * MM
          h = [h, z0 - bb.min.z.to_f].max
        end
      end
      h
    rescue StandardError
      0.0
    end

    # 면의 가로 모서리 선 중 마우스(p)와 가장 가까운 것과, 그 선에 붙은 세로 면을 찾는다.
    # up = true 면 선 위로 올라가는 세로 면만(천장 턱), false 면 아무 세로 면(벽 윗면 아래의 벽면)
    def self.edge_wall(first, limit, up)
      f = first[:face]; tr = first[:tr]; p = first[:pt]
      best = nil
      f.edges.each do |e|
        a = e.start.position.transform(tr); b = e.end.position.transform(tr)
        d = V.sub(b, a)
        next if d[2].abs > 0.5 * MM
        len2 = d[0] * d[0] + d[1] * d[1]
        next if len2 < 1.0e-9
        k = ((p.x.to_f - a.x.to_f) * d[0] + (p.y.to_f - a.y.to_f) * d[1]) / len2
        k = [[k, 0.0].max, 1.0].min
        cx = a.x.to_f + d[0] * k; cy = a.y.to_f + d[1] * k
        dist = Math.sqrt((p.x.to_f - cx)**2 + (p.y.to_f - cy)**2)
        next if dist > limit
        other = e.faces.find do |g|
          next false if g == f || !g.valid?
          gn = wnormal(g, tr)
          next false unless gn && gn[2].abs < 0.05
          !up || g.bounds.center.transform(tr).z.to_f > a.z.to_f + 1.0 * MM
        end
        next unless other
        best = { dist: dist, face: other, c: Geom::Point3d.new(cx, cy, a.z.to_f) } if best.nil? || dist < best[:dist]
      end
      best
    end

    # 위에서 내려다본 벽 윗면: 마우스와 가장 가까운 윗면 모서리 선 아래의 벽면. [벽, 방 쪽 방향, 선 위의 점]
    def self.wall_from_top(first)
      best = edge_wall(first, 200.0 * MM, false)
      return nil unless best
      nw = wnormal(best[:face], first[:tr])
      n = V.norm([nw[0], nw[1], 0.0])
      return nil unless n
      # 벽 윗면(마우스 쪽)의 반대 방향이 방 쪽
      n = [-n[0], -n[1], 0.0] if V.dot(n, V.sub(first[:pt], best[:c])) > 0
      [{ face: best[:face], tr: first[:tr] }, n, best[:c]]
    end

    # 올려다본 천장 면에서, 가까운(150 이내) '천장이 끝나며 위로 꺾이는 선'(커튼박스 앞선).
    # [위로 올라가는 턱 면, 천장 쪽을 향한 방향, 선 위의 점]
    def self.step_from_ceiling(first)
      best = edge_wall(first, 150.0 * MM, true)
      return nil unless best
      nw = wnormal(best[:face], first[:tr])
      n = V.norm([nw[0], nw[1], 0.0])
      return nil unless n
      n = [-n[0], -n[1], 0.0] if V.dot(n, V.sub(first[:pt], best[:c])) < 0
      [{ face: best[:face], tr: first[:tr] }, n, best[:c]]
    end

    # 마우스가 바닥/천장 면 위일 때: 가까운(150 이내) 벽을 찾는다. [벽, 벽 법선, 벽 위의 점]
    def self.near_wall(model, org)
      best = nil
      24.times do |i|
        a = i * Math::PI / 12.0
        hh = hit(model, org, [Math.cos(a), Math.sin(a), 0.0])
        next unless hh && hh[:face] && hh[:dist] < 400.0 * MM
        next if skip_path?(hh[:path])
        fn = wnormal(hh[:face], hh[:tr])
        next unless fn && fn[2].abs < 0.05
        nn = V.norm([fn[0], fn[1], 0.0])
        next unless nn
        back = V.sub(org, hh[:pt])
        nn = [-nn[0], -nn[1], 0.0] if V.dot(nn, back) < 0
        perp = V.dot(back, nn)
        next if perp > 150.0 * MM
        best = { perp: perp, n: nn, hit: hh } if best.nil? || perp < best[:perp]
      end
      return nil unless best
      [best[:hit], best[:n], V.pt(org, best[:n], -best[:perp])]
    end

    # v = 세로, w = 가로 (인치). kind = :base(걸레받이) / :mould(몰딩)
    def self.find(view, x, y, v, w, kind, through = false)
      model = view.model
      ray = view.pickray(x, y)
      rd = V.norm(V.arr(ray[1]))
      first = hit(model, ray[0], rd, false)
      return nil unless first && first[:face]
      return nil if skip_path?(first[:path])
      nw = wnormal(first[:face], first[:tr])
      return nil unless nw
      floor = kind == :base
      off = [v / 2.0, 30.0 * MM].min
      wall = nil; n = nil; base = nil; z0 = nil; ceil = false; step = false
      if nw[2].abs < 0.05
        # 마우스가 벽면 위
        n = V.norm([nw[0], nw[1], 0.0])
        n = [-n[0], -n[1], 0.0] if V.dot(n, rd) > 0
        wall = first
        zs = first[:face].vertices.map { |q| q.position.transform(first[:tr]).z.to_f }
        if floor
          dn = hit(model, V.pt(first[:pt], n, 2.0 * MM), [0.0, 0.0, -1.0], false)
          z0 = dn ? own_z(dn, true) : zs.min
        else
          # 바로 위 천장. 천장이 없으면 벽 꼭대기 선
          upv = hit(model, V.pt(first[:pt], n, 2.0 * MM), UP, false)
          uz = upv ? own_z(upv, false) : nil
          ceil = !uz.nil? && uz <= zs.max + 1.0 * MM
          z0 = ceil ? uz : zs.max
          # 천장이 없으면: 벽 꼭대기에서 정해 둔 만큼 내려온 줄(= 천장이 올 자리)에 단다
          if !ceil && (dz = DabinBaseboard.drop * MM) > 0 && zs.max - dz > zs.min + 50.0 * MM
            z0 = zs.max - dz
          end
          # 짚은 면이 벽이 아니라 '천장 턱'(커튼박스 안쪽 면)인지: 면 아래가 비어 있고, 면 뒤쪽 아래에 천장이 있다
          bz = zs.min
          dn = hit(model, V.pt(first[:pt], n, 2.0 * MM), [0.0, 0.0, -1.0], false)
          if dn && bz - dn[:pt].z.to_f > 1000.0 * MM
            q = Geom::Point3d.new(first[:pt].x.to_f - n[0] * 20.0 * MM, first[:pt].y.to_f - n[1] * 20.0 * MM, bz - 5.0 * MM)
            bh = hit(model, q, UP, false)
            if bh && (bh[:pt].z.to_f - bz).abs < 2.0 * MM
              step = true; ceil = true
              n = [-n[0], -n[1], 0.0]
              z0 = bz
            end
          end
        end
        base = Geom::Point3d.new(first[:pt].x.to_f, first[:pt].y.to_f, z0)
      elsif nw[2].abs > 0.95
        if floor
          # 마우스가 바닥 위
          z0 = first[:pt].z.to_f
          off = [off, [own_height(model, z0, true) + 10.0 * MM, 400.0 * MM].min].max
          r = near_wall(model, V.pt(first[:pt], UP, off))
          return nil unless r
          wall, n, q = r
          base = Geom::Point3d.new(q.x.to_f, q.y.to_f, z0)
        elsif rd[2] > 0
          # 올려다본 천장 위
          z0 = first[:pt].z.to_f
          ceil = true
          off = [off, [own_height(model, z0, false) + 10.0 * MM, 400.0 * MM].min].max
          r = near_wall(model, V.pt(first[:pt], UP, -off))
          if r
            wall, n, q = r
            base = Geom::Point3d.new(q.x.to_f, q.y.to_f, z0)
          else
            # 벽이 없으면 천장이 끝나는 턱(커튼박스 앞선)을 찾는다
            r = step_from_ceiling(first)
            return nil unless r
            wall, n, base = r
            z0 = base.z.to_f
            step = true
          end
        else
          # 위에서 내려다본 벽 윗면 (천장이 없는 모델)
          r = wall_from_top(first)
          return nil unless r
          wall, n, base = r
          z0 = base.z.to_f
          if (dz = DabinBaseboard.drop * MM) > 0
            z0 -= dz
            base = Geom::Point3d.new(base.x.to_f, base.y.to_f, z0)
          end
        end
      else
        return nil
      end
      u = [-n[1], n[0], 0.0]
      off = [off, [own_height(model, z0, floor) + 10.0 * MM, 400.0 * MM].min].max
      zr = floor ? z0 + off : z0 - off
      zq = floor ? zr + 0.37 * MM : zr - 0.37 * MM
      if step
        # 천장 턱: 턱 면은 천장 위로 올라가 있으므로 천장 바로 위 높이에서 폭을 읽는다
        iv = interval(wall[:face], wall[:tr], base, u, z0 + 3.0 * MM, 0.0, true)
        return nil unless iv
        s0, s1 = iv
        zq = zr
      else
        iv = interval(wall[:face], wall[:tr], base, u, zq, 0.0, through)
        return nil unless iv
        s0 = extend_end(model, base, u, n, zq, iv[0], -1.0, through)
        s1 = extend_end(model, base, u, n, zq, iv[1], 1.0, through)
      end
      if through
        # 통과: 창·문 구멍과 샤시 틀을 무시하고 옆 벽(방 모서리)까지 간다
        o1 = wall_stop(model, base, u, n, zr, 1.0, w)
        o0 = wall_stop(model, base, u, n, zr, -1.0, w)
      else
        # 마우스 위치에서 좌우로 훑어 막히는 곳
        org = line_pt(base, u, n, 0.0, w / 2.0, zr)
        o1 = hit(model, org, [u[0], u[1], 0.0])
        o0 = hit(model, org, [-u[0], -u[1], 0.0])
      end
      f0 = s0; f1 = s1
      oc1 = own_corner(model, base, u, n, z0, floor, 1.0, w)
      oc1 = nil if oc1 && (oc1[0] - s1) > 1.0 * MM   # 벽 끝을 지나서 닿으면 바깥 모서리 쪽이므로 제외
      oc0 = own_corner(model, base, u, n, z0, floor, -1.0, w)
      oc0 = nil if oc0 && (s0 - oc0[0]) > 1.0 * MM
      if oc1
        s1 = oc1[1]; k1 = :inner; d1 = '먼저 넣은 것에 맞춤'
      elsif through && o1
        # 통과: 창이 옆 벽까지 이어져 건너편에 같은 면의 벽이 없어도, 옆 벽(방 모서리)까지 간다
        s1 = V.dot(V.sub(o1[:pt], base), u); k1 = :inner; d1 = '통과: 옆 벽까지'
      else
        s1, k1, d1 = resolve(model, base, u, n, zq, zr, s1, 1.0, o1, w)
      end
      if oc0
        s0 = oc0[1]; k0 = :inner; d0 = '먼저 넣은 것에 맞춤'
      elsif through && o0
        s0 = V.dot(V.sub(o0[:pt], base), u); k0 = :inner; d0 = '통과: 옆 벽까지'
      else
        s0, k0, d0 = resolve(model, base, u, n, zq, zr, s0, -1.0, o0, w)
      end
      dbg = "턱=#{step} 천장=#{ceil} 통과=#{through} 훑는높이=#{mmr(zr - z0)} 면끝=#{mmr(f0)}~#{mmr(f1)} | 시작쪽: #{d0} | 끝쪽: #{d1}"
      if ceil
        # 몰딩은 마우스 자리의 천장 높이를 따라가고, 천장 높이가 바뀌는 곳(커튼박스 등)에서 끝난다
        l1 = ceil_limit(model, base, u, n, z0, w, s1, 1.0)
        if l1 < s1 - 1.0 * MM
          s1 = l1; k1 = :inner
          oc1 = nil if oc1 && (oc1[1] - s1).abs > 3.0 * MM
        end
        l0 = ceil_limit(model, base, u, n, z0, w, s0, -1.0)
        if l0 > s0 + 1.0 * MM
          s0 = l0; k0 = :inner
          oc0 = nil if oc0 && (oc0[1] - s0).abs > 3.0 * MM
        end
      end
      extra = []
      e1 = nil; e0 = nil
      # 바깥 모서리 너머 꺾인 면에 이미 넣어 둔 조각이 있으면, 턱 조각을 또 만들지 않고 그 조각과 45도로 맞춘다
      op1 = k1 == :outer ? outer_partner(model, base, u, n, z0, floor, s1, 1.0, w) : nil
      op0 = k0 == :outer ? outer_partner(model, base, u, n, z0, floor, s0, -1.0, w) : nil
      unless step
        e1 = k1 == :outer && op1.nil? ? short_return(model, base, u, n, z0, zr, s1, 1.0, w) : nil
        e0 = k0 == :outer && op0.nil? ? short_return(model, base, u, n, z0, zr, s0, -1.0, w) : nil
        extra << e1 if e1
        extra << e0 if e0
      end
      # 45도(도메)는 이어 붙일 상대 조각이 있을 때만 딴다. 혼자 놓일 때는 끝까지 직각으로 마감한다.
      # 상대가 있으면 클릭할 때 상대 조각의 끝도 45도로 다시 자른다 (recut)
      recut = []
      ends = [[1, s1, k1, oc1, e1, op1], [0, s0, k0, oc0, e0, op0]].map do |idx, se, kk, oc, ex, op|
        pt = line_pt(base, u, n, se, 0.0, z0)
        if kk == :inner
          g = oc ? oc[2] : nil
          pe = g ? partner_end(g, pt) : nil
          if g && pe
            recut << [g, pt, :inner] unless pe == :unknown
          elsif g
            se = oc[0]; kk = :flat      # 상대의 중간에 닿는 곳: 그 앞면에 직각으로 붙인다
          else
            kk = :flat
          end
        elsif kk == :outer && ex.nil?
          g = op
          pe = g ? partner_end(g, pt) : nil
          if g && pe
            recut << [g, pt, :outer] unless pe == :unknown
          else
            kk = :flat
          end
        end
        [idx, se, kk]
      end
      ends.each do |idx, se, kk|
        if idx == 1
          s1 = se; k1 = kk
        else
          s0 = se; k0 = kk
        end
      end
      # 자동 턱 조각의 먼 쪽 끝도 같은 규칙
      extra.each do |ex|
        fi = ex[:k1] == :outer ? 0 : 1
        next unless (fi == 0 ? ex[:k0] : ex[:k1]) == :inner
        se = fi == 0 ? ex[:s0] : ex[:s1]
        dir = fi == 0 ? -1.0 : 1.0
        pt = line_pt(ex[:a], ex[:u], ex[:n], se, 0.0, z0)
        g = crossing_at(model, ex[:a], ex[:u], ex[:n], z0, floor, se, dir, w, ex[:s1] - ex[:s0])
        pe = g ? partner_end(g, pt) : nil
        if g && pe
          recut << [g, pt, :inner] unless pe == :unknown
        else
          ex[fi == 0 ? :k0 : :k1] = :flat
        end
      end
      short = (s1 - s0) - (k0 == :inner ? w : 0.0) - (k1 == :inner ? w : 0.0)
      return nil if short < 1.0 * MM
      dbg += " | 다시자를상대=#{recut.size}"
      dbg += " | 턱조각=#{extra.size}"
      { a: base, u: u, n: n, s0: s0, s1: s1, k0: k0, k1: k1, dbg: dbg, extra: extra, recut: recut }
    end
  end

  # ---------------------------------------------------------------
  # 도구
  # ---------------------------------------------------------------
  class BaseTool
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
    END_NAMES = { inner: '안쪽45도', outer: '바깥45도', flat: '직각' }.freeze unless defined?(END_NAMES)

    def activate
      @fit = nil
      @err = false
      @through = false
      @lock = nil
      @lx = nil; @ly = nil
      DabinBaseboard.crumb('도구 켬')
      show_help
    end

    def deactivate(view)
      DabinBaseboard.crumb('도구 끔')
      view.invalidate
    end

    def resume(view)
      show_help
      view.invalidate
    end

    def ty
      DabinBaseboard.type
    end

    def kind
      ty == 'base' ? :base : :mould
    end

    def show_help
      where = ty == 'base' ? '벽과 바닥이 만나는 선' : '벽과 천장이 만나는 선(천장이 없으면 벽 꼭대기 선)'
      Sketchup.status_text = "#{DabinBaseboard.label}: #{where}에 마우스를 올리고 클릭하세요. Shift = 누른 채 마우스를 옮기면 마우스가 가리키는 곳(면·선·점)까지만 생깁니다 (늘이기·줄이기). (숫자 입력 = 높이 변경)"
      Sketchup.vcb_label = '높이'
      Sketchup.vcb_value = DabinBaseboard.dims[0].round.to_s
    end

    def enableVCB?
      true
    end

    def onUserText(text, view)
      v = text.to_f
      if v >= 1 && v <= 500
        Sketchup.write_default(DICT, DabinBaseboard.keys(ty)[0], v)
      else
        UI.beep
      end
      show_help
      view.invalidate
    end

    def onCancel(_reason, view)
      @fit = nil
      view.invalidate
    end

    # 놓인 방향 기준 [세로, 벽에서 나오는 길이] 인치
    def dims
      v, w = DabinBaseboard.extent
      [v / 25.4, w / 25.4]
    end

    def probe(view, x, y)
      return stretch(view, x, y) if @lock
      v, w = dims
      Finder.find(view, x, y, v, w, kind, false)
    rescue StandardError => e
      unless @err
        @err = true
        DabinBaseboard.log("찾기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
      end
      nil
    end

    # Shift 를 누른 채: 그때 잡혀 있던 조각을 붙잡아 두고, 마우스가 가리키는 곳(스케치업이 잡아 주는 면·선·점)까지 그쪽 끝을 늘인다.
    # 마우스가 조각 왼쪽 바깥에 있으면 왼쪽 끝이, 오른쪽 바깥에 있으면 오른쪽 끝이 늘어난다. 늘인 끝은 직각으로 마감한다.
    def stretch(view, x, y)
      lk = @lock
      @ip ||= Sketchup::InputPoint.new
      @ip.pick(view, x, y)
      return lk unless @ip.valid?
      pos = @ip.position
      s = V.dot(V.sub([pos.x.to_f, pos.y.to_f, pos.z.to_f], lk[:a]), lk[:u])
      tol = 1.0 / 25.4
      fit = lk.dup
      keep = nil
      lk[:ps] ||= s            # Shift 를 누른 순간 마우스가 있던 자리
      if s > lk[:s1] + tol
        fit[:s1] = s; fit[:k1] = :flat; keep = lk[:s0]
      elsif s < lk[:s0] - tol
        fit[:s0] = s; fit[:k0] = :flat; keep = lk[:s1]
      else
        # 조각 안쪽을 가리키면 줄인다: Shift 를 누를 때 가까웠던 끝은 그대로 두고, 반대쪽 끝이 마우스가 가리키는 곳으로 온다
        near0 = (lk[:ps] - lk[:s0]).abs <= (lk[:s1] - lk[:ps]).abs
        if near0
          return lk if s - lk[:s0] < 5.0 * tol || lk[:s1] - s < tol
          fit[:s1] = s; fit[:k1] = :flat; keep = lk[:s0]
        else
          return lk if lk[:s1] - s < 5.0 * tol || s - lk[:s0] < tol
          fit[:s0] = s; fit[:k0] = :flat; keep = lk[:s1]
        end
      end
      # 늘인 쪽 끝에 딸려 있던 턱 조각·상대 조각 다시 자르기는 뺀다 (반대쪽 끝 것은 그대로)
      fit[:extra] = []
      fit[:recut] = (lk[:recut] || []).select do |_g, pt, _k|
        q = pt.respond_to?(:to_a) ? pt.to_a.map(&:to_f) : pt
        (V.dot(V.sub(q, lk[:a]), lk[:u]) - keep).abs < 5.0 / 25.4
      end
      fit[:dbg] = "#{lk[:dbg]} | Shift 길이 조절"
      # 늘인 끝이, 꺾인 벽에 먼저 넣어 둔 조각의 끝과 모서리에서 만나면 둘을 45도로 맞물린다 (엇갈려 튀어나오지 않게)
      ei = keep == lk[:s0] ? 1 : 0
      mate = stretch_mate(view.model, lk, fit, ei)
      if mate
        fit[ei == 1 ? :s1 : :s0] = mate[:s]
        fit[ei == 1 ? :k1 : :k0] = mate[:kind]
        fit[:recut] = fit[:recut] + [[mate[:g], mate[:pt], mate[:kind], mate[:t]]]
        fit[:dbg] += " | 늘인 끝 맞물림 #{mate[:kind]}"
      end
      fit
    end

    # 늘인 끝(ei: 0 = 시작, 1 = 끝) 가까이에서, 직각으로 꺾여 놓인 조각의 끝을 찾는다.
    # 찾으면 { g: 그 조각, s: 내 벽선 위의 모서리 자리, t: 그 조각 벽선 위의 모서리 자리, pt: 모서리 점, kind: :inner / :outer }
    def stretch_mate(model, lk, fit, ei)
      return nil unless model.edit_transform.identity?
      mm = 1.0 / 25.4
      knd = kind == :base ? 'base' : 'mould'
      _v, w = dims
      # 조각 목록은 Shift 를 누르고 있는 동안 한 번만 읽는다 (마우스를 옮길 때마다 다시 읽지 않는다)
      lk[:mates] ||= Runs.all(model.active_entities, knd).filter_map do |g, _r|
        sv = g.get_attribute(DICT, 'seg')
        next unless sv.is_a?(Array) && sv.size == 9
        tr = Runs.full_tr(g)
        p0 = Geom::Point3d.new(sv[0], sv[1], sv[2]).transform(tr)
        uu = Geom::Vector3d.new(sv[3], sv[4], 0.0).transform(tr)
        nn = Geom::Vector3d.new(sv[5], sv[6], 0.0).transform(tr)
        next unless uu.valid? && nn.valid?
        uu.normalize!; nn.normalize!
        { g: g, p: [p0.x.to_f, p0.y.to_f, p0.z.to_f], u: [uu.x.to_f, uu.y.to_f], n: [nn.x.to_f, nn.y.to_f], t: [sv[7].to_f, sv[8].to_f],
          k: [(g.get_attribute(DICT, 'k0') || 'flat').to_s, (g.get_attribute(DICT, 'k1') || 'flat').to_s],
          w: [g.get_attribute(DICT, 'sp_v').to_f, g.get_attribute(DICT, 'sp_w').to_f].max * mm }
      end
      a = V.arr(lk[:a]); u = lk[:u]; n = lk[:n]
      dir = ei == 1 ? 1.0 : -1.0
      s_new = ei == 1 ? fit[:s1] : fit[:s0]
      s_far = ei == 1 ? fit[:s0] : fit[:s1]
      best = nil
      lk[:mates].each do |m|
        next unless m[:g].valid?
        next if (a[2] - m[:p][2]).abs > 80.0 * mm
        cr = u[0] * m[:u][1] - u[1] * m[:u][0]
        next if cr.abs < 0.98                                  # 직각으로 꺾인 것만
        dx = m[:p][0] - a[0]; dy = m[:p][1] - a[1]
        sc = (dx * m[:u][1] - dy * m[:u][0]) / cr              # 모서리(두 벽선이 만나는 곳): 내 벽선 위의 자리
        tc = (dx * u[1] - dy * u[0]) / cr                      # 같은 곳: 그 조각 벽선 위의 자리
        tol = [w, m[:w]].max + 60.0 * mm
        next unless (sc - s_far) * dir > 10.0 * mm && (s_new - sc).abs <= tol
        e2 = (m[:t][0] - tc).abs <= (m[:t][1] - tc).abs ? 0 : 1
        next unless (m[:t][e2] - tc).abs <= tol
        f = (m[:n][0] * u[0] + m[:n][1] * u[1]) * dir          # 그 조각이 붙은 벽면이 보는 쪽
        knd2 = f > 0.9 ? :outer : (f < -0.9 ? :inner : nil)
        next unless knd2
        # 그 조각의 몸통은 모서리에서 (바깥 모서리면 내 벽 뒤쪽, 안쪽 모서리면 내 벽 앞쪽으로) 뻗어 있어야 한다
        sg = m[:t][1 - e2] > tc ? 1.0 : -1.0
        side = (m[:u][0] * n[0] + m[:u][1] * n[1]) * sg
        next unless knd2 == :outer ? side < -0.9 : side > 0.9
        next unless m[:k][e2] == 'flat' || m[:k][e2] == knd2.to_s   # 이미 다른 조각과 맞물린 끝은 건드리지 않는다
        d = (s_new - sc).abs
        best = [d, m, sc, tc, knd2] if best.nil? || d < best[0]
      end
      return nil unless best
      _d, m, sc, tc, knd2 = best
      { g: m[:g], s: sc, t: tc, kind: knd2, pt: Finder.line_pt(lk[:a], u, n, sc, 0.0, a[2]) }
    rescue StandardError => e
      DabinBaseboard.log("늘인 끝 맞물림 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    def onMouseMove(flags, x, y, view)
      shift = (flags & CONSTRAIN_MODIFIER_MASK) != 0
      @through = false
      if shift
        @lock ||= @fit          # 누르는 순간 잡혀 있던 조각을 붙잡는다
      else
        @lock = nil
      end
      @lx = x; @ly = y
      refresh(view)
    end

    def refresh(view)
      @fit = @lx ? probe(view, @lx, @ly) : nil
      tip = @fit ? "#{DabinBaseboard.type_name} 길이 #{((@fit[:s1] - @fit[:s0]) * 25.4).round}" : ''
      tip += ' (길이 조절)' if @fit && @lock
      view.tooltip = tip
      view.invalidate
    end

    # Shift를 누르고 있는 동안: 잡혀 있던 조각을 마우스 쪽으로 늘인다 (stretch)
    def onKeyDown(key, repeat, _flags, view)
      return unless key == CONSTRAIN_MODIFIER_KEY
      DabinBaseboard.crumb("Shift 누름 (붙잡을 조각 #{@fit ? '있음' : '없음'})") unless repeat.to_i > 1
      @lock ||= @fit
      refresh(view)
      DabinBaseboard.crumb('Shift 누름 처리 끝') unless repeat.to_i > 1
    end

    def onKeyUp(key, _repeat, _flags, view)
      return unless key == CONSTRAIN_MODIFIER_KEY
      DabinBaseboard.crumb('Shift 뗌')
      @lock = nil
      refresh(view)
    end

    # 한쪽 끝의 단면 점들 (which: 0 = 시작, 1 = 끝). 모서리에서는 45도로 잘린 모양이 된다
    def section(fit, which)
      k = which == 0 ? fit[:k0] : fit[:k1]
      sgn = which == 0 ? 1.0 : -1.0
      s_end = which == 0 ? fit[:s0] : fit[:s1]
      sp = fit[:spec] || DabinBaseboard.cur_spec
      DabinBaseboard.profile_up(sp[:ty], sp[:shape], sp[:v], sp[:w], sp[:o]).map do |x, yu|
        xi = x / 25.4
        d = case k
            when :inner then sgn * xi
            when :outer then -sgn * xi
            else 0.0
            end
        V.pt(fit[:a], fit[:u], s_end + d, fit[:n], xi, [0, 0, 1], yu / 25.4)
      end
    end

    # 미리보기에서 길이 방향 선을 그을 꼭지점만 고른다: 각진 모서리와, 곡선이 시작하고 끝나는 자리.
    # (곡선을 이루는 점마다 선을 그으면 줄이 너무 많아진다)
    def key_idx(loop)
      m = loop.size
      sharp = (0...m).map do |i|
        a = V.norm(V.sub(loop[i], loop[i - 1]))
        b = V.norm(V.sub(loop[(i + 1) % m], loop[i]))
        a.nil? || b.nil? || V.dot(a, b) < 0.9
      end
      (0...m).select { |i| sharp[i] || sharp[i - 1] || sharp[(i + 1) % m] }
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @fit
        ([@fit] + (@fit[:extra] || [])).each { |sg| (section(sg, 0) + section(sg, 1)).each { |q| bb.add(q) } }
      end
      bb
    end

    def draw(view)
      return unless @fit
      view.line_stipple = ''
      blue = Sketchup::Color.new(30, 90, 200)
      fill = Sketchup::Color.new(40, 110, 230, 90)
      v, w = dims
      p0 = section(@fit, 0); p1 = section(@fit, 1)
      zs = kind == :base ? v : -v
      e0 = { inner: w, outer: -w }[@fit[:k0]] || 0.0
      e1 = { inner: -w, outer: w }[@fit[:k1]] || 0.0
      front = [V.pt(@fit[:a], @fit[:u], @fit[:s0] + e0, @fit[:n], w),
               V.pt(@fit[:a], @fit[:u], @fit[:s1] + e1, @fit[:n], w),
               V.pt(@fit[:a], @fit[:u], @fit[:s1] + e1, @fit[:n], w, [0, 0, 1], zs),
               V.pt(@fit[:a], @fit[:u], @fit[:s0] + e0, @fit[:n], w, [0, 0, 1], zs)]
      view.drawing_color = fill
      view.draw(GL_QUADS, front)
      view.line_width = 2
      view.drawing_color = blue
      view.draw(GL_LINE_LOOP, p0)
      view.draw(GL_LINE_LOOP, p1)
      lines = []
      key_idx(p0).each { |i| lines << p0[i] << p1[i] }
      view.draw(GL_LINES, lines)
      # 자동으로 같이 들어가는 짧은 턱 조각
      (@fit[:extra] || []).each do |sg|
        q0 = section(sg, 0); q1 = section(sg, 1)
        view.draw(GL_LINE_LOOP, q0)
        view.draw(GL_LINE_LOOP, q1)
        ls = []
        key_idx(q0).each { |i| ls << q0[i] << q1[i] }
        view.draw(GL_LINES, ls)
      end
      # 이어 붙이면 먼저 넣은 조각의 끝도 45도로 다시 잘린다. 그 바뀔 모양을 주황색으로 같이 보여 준다
      (@fit[:recut] || []).each do |g, pt, kind, sn|
        ps = partner_seg(g, pt, kind, sn)
        next unless ps
        seg, which = ps
        tr = Runs.full_tr(g)
        cut = section(seg, which).map { |q| q.transform(tr) }
        far = section(seg, 1 - which).map { |q| q.transform(tr) }
        view.line_width = 3
        view.drawing_color = Sketchup::Color.new(240, 120, 20)
        view.draw(GL_LINE_LOOP, cut)
        view.line_width = 1
        ls = []
        key_idx(cut).each { |i| ls << cut[i] << far[i] }
        view.draw(GL_LINES, ls)
      end
      anchor = front[2]
      sc = view.screen_coords(anchor)
      view.draw_text(Geom::Point3d.new(sc.x + 10, sc.y - 20, 0),
                     "#{DabinBaseboard.label}  길이 #{((@fit[:s1] - @fit[:s0]) * 25.4).round}#{@lock ? '  (늘이기)' : ''}  끝: #{END_NAMES[@fit[:k0]]}/#{END_NAMES[@fit[:k1]]}")
    end

    def self.newell(pts)
      x = 0.0; y = 0.0; z = 0.0
      pts.each_with_index do |a, i|
        b = pts[(i + 1) % pts.size]
        x += (a.y.to_f - b.y.to_f) * (a.z.to_f + b.z.to_f)
        y += (a.z.to_f - b.z.to_f) * (a.x.to_f + b.x.to_f)
        z += (a.x.to_f - b.x.to_f) * (a.y.to_f + b.y.to_f)
      end
      Geom::Vector3d.new(x, y, z)
    end

    # 두 끝 단면을 이어 덩어리를 만든다
    def self.build_solid(ents, p0, p1, miter0 = false, miter1 = false)
      polys = [p0, p1.reverse]
      p0.each_index do |i|
        j = (i + 1) % p0.size
        polys << [p0[i], p1[i], p1[j], p0[j]]
      end
      polys.each do |pts|
        f = ents.add_face(pts)
        next unless f
        want = newell(pts)
        f.reverse! if want.length.to_f > 1.0e-9 && (f.normal % want) < 0
      end
      # 곡면을 이루는 면 사이의 줄은 숨겨서 매끈하게 보이게 한다 (각진 모서리는 그대로)
      ents.grep(Sketchup::Edge).each do |e|
        fs = e.faces
        next unless fs.size == 2
        next unless (fs[0].normal % fs[1].normal) > 0.94
        e.soft = true
        e.smooth = true
      end
      # 45도로 맞물리는 끝: 윗면·아랫면처럼 옆 조각과 한 평면으로 이어지는 곳의 이음선은 숨긴다.
      # (앞면이 꺾이는 모서리 선은 실제 모서리이므로 그대로 둔다)
      key = lambda { |q| [(q.x.to_f * 1000).round, (q.y.to_f * 1000).round, (q.z.to_f * 1000).round] }
      [[p0, miter0], [p1, miter1]].each do |pts, on|
        next unless on
        set = {}
        pts.each { |q| set[key.call(q)] = true }
        ents.grep(Sketchup::Edge).each do |e|
          next unless set[key.call(e.start.position)] && set[key.call(e.end.position)]
          side = e.faces.find { |f| f.vertices.any? { |v| !set[key.call(v.position)] } }
          next unless side && side.normal.z.abs > 0.99
          e.hidden = true
        end
      end
    end

    # 조각 하나를 그룹으로 만든다. 나중에 끝을 다시 자를 수 있게 치수 정보를 같이 적어 둔다
    def make_piece(model, sg)
      sp = sg[:spec] || DabinBaseboard.cur_spec
      inv = model.edit_transform.inverse
      g = model.active_entities.add_group
      p0 = section(sg, 0).map { |q| q.transform(inv) }
      p1 = section(sg, 1).map { |q| q.transform(inv) }
      BaseTool.build_solid(g.entities, p0, p1)
      base = sp[:ty] == 'base'
      mname = base ? '다빈_걸레받이' : '다빈_몰딩'
      g.material = nil          # 색 없이 만든다 (칠은 묶음에 한 번)
      if (base && sp[:shape] == '히든') || sp[:ty] == 'hmo'          # 히든은 제품 색(PVC 백색)이 있다
        pm = model.materials['PVC 백색']
        unless pm
          pm = model.materials.add('PVC 백색')
          pm.color = Sketchup::Color.new(244, 244, 242)
        end
        g.material = pm
      end
      g.name = DabinBaseboard.spec_label(sp)
      g.set_attribute(DICT, base ? 'base' : 'mould', true)
      g.set_attribute(DICT, 'wood', true) if DabinBaseboard.wood?
      if model.edit_transform.identity?
        a = sg[:a]
        g.set_attribute(DICT, 'seg', [a.x.to_f, a.y.to_f, a.z.to_f, sg[:u][0], sg[:u][1], sg[:n][0], sg[:n][1], sg[:s0], sg[:s1]])
        g.set_attribute(DICT, 'k0', sg[:k0].to_s)
        g.set_attribute(DICT, 'k1', sg[:k1].to_s)
        g.set_attribute(DICT, 'sp_ty', sp[:ty])
        g.set_attribute(DICT, 'sp_shape', sp[:shape])
        g.set_attribute(DICT, 'sp_v', sp[:v].to_f)
        g.set_attribute(DICT, 'sp_w', sp[:w].to_f)
        g.set_attribute(DICT, 'sp_o', sp[:o].to_i)
      end
      lname = DabinBaseboard.wood? ? '목공' : (base ? '걸레받이' : '몰딩')          # 목공으로 넣는 것은 목공 태그로
      g.layer = model.layers[lname] || model.layers.add(lname)
      g
    end

    # 먼저 넣어 둔 상대 조각을, 이 모서리(pt)에 닿은 끝을 kind 로 바꾼 모양으로 읽어 온다. [조각 정보, 어느 끝]
    def partner_seg(g, pt, kind, snew = nil)
      return nil unless g && g.valid?
      which = Finder.partner_end(g, pt)
      return nil unless which == 0 || which == 1
      sv = g.get_attribute(DICT, 'seg')
      sp = { ty: g.get_attribute(DICT, 'sp_ty'), shape: g.get_attribute(DICT, 'sp_shape').to_s,
             v: g.get_attribute(DICT, 'sp_v').to_f, w: g.get_attribute(DICT, 'sp_w').to_f,
             o: g.get_attribute(DICT, 'sp_o').to_i }
      return nil unless sp[:ty] && sp[:v] > 0 && sp[:w] > 0
      seg = { a: Geom::Point3d.new(sv[0], sv[1], sv[2]), u: [sv[3], sv[4], 0.0], n: [sv[5], sv[6], 0.0],
              s0: sv[7], s1: sv[8],
              k0: (g.get_attribute(DICT, 'k0') || 'flat').to_sym, k1: (g.get_attribute(DICT, 'k1') || 'flat').to_sym,
              spec: sp }
      seg[which == 0 ? :k0 : :k1] = kind
      seg[which == 0 ? :s0 : :s1] = snew if snew        # 늘인 조각과 맞물릴 때: 끝 자리도 모서리에 맞춘다
      [seg, which]
    rescue StandardError
      nil
    end

    # 먼저 넣어 둔 상대 조각의, 이 모서리(pt)에 닿은 끝을 45도로 다시 자른다
    def recut(g, pt, kind, snew = nil)
      ps = partner_seg(g, pt, kind, snew)
      return unless ps
      seg, which = ps
      return if snew.nil? && (g.get_attribute(DICT, which == 0 ? 'k0' : 'k1') || 'flat').to_sym == kind
      ge = g.respond_to?(:entities) ? g.entities : g.definition.entities
      ge.clear!
      BaseTool.build_solid(ge, section(seg, 0), section(seg, 1))
      g.set_attribute(DICT, which == 0 ? 'k0' : 'k1', kind.to_s)
      if snew
        sv = g.get_attribute(DICT, 'seg').to_a.dup
        sv[which == 0 ? 7 : 8] = snew
        g.set_attribute(DICT, 'seg', sv)
      end
    end

    def onLButtonDown(flags, x, y, view)
      @through = false
      @lock = nil if (flags & CONSTRAIN_MODIFIER_MASK).zero?
      DabinBaseboard.crumb("클릭 시작#{@lock ? ' (Shift 늘이기)' : ''}")
      fit = probe(view, x, y)
      unless fit
        UI.beep
        return
      end
      model = view.model
      model.start_operation("#{DabinBaseboard.type_name} 넣기", true)
      begin
        segs = [fit] + (fit[:extra] || [])
        # 히든: 먼저 벽을 파고 바닥을 그만큼 늘린 뒤, 파인 자리에 PVC 히든 몰딩을 넣는다 (한 번의 되돌리기로 함께 돌아간다)
        if DabinBaseboard.hidden?
          hv, hw = DabinBaseboard.dims
          segs.each { |sg| Hidden.carve(model, sg, hv, hw) }
        elsif DabinBaseboard.type == 'hmo'
          hv, hw = DabinBaseboard.dims
          segs.each { |sg| Hidden.carve_ceiling(model, sg, hv, hw) }
        end
        fresh = segs.map { |sg| make_piece(model, sg) }
        (fit[:recut] || []).each { |g, pt, kind, sn| recut(g, pt, kind, sn) }
        # 이어진 조각들을 한 묶음으로. 묶다가 문제가 생겨도 조각은 그대로 남게 따로 감싼다
        joined = begin
          Runs.join(model, fresh)
        rescue StandardError => e
          DabinBaseboard.log("묶기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
          -1
        end
        model.commit_operation
        DabinBaseboard.log("묶음: 조각 #{joined}개가 한 그룹")
        DabinBaseboard.log("넣기 완료: #{DabinBaseboard.label} 길이 #{((fit[:s1] - fit[:s0]) * 25.4).round} 끝 #{fit[:k0]}/#{fit[:k1]} || #{fit[:dbg]}")
      rescue Hidden::Fail => e
        model.abort_operation
        DabinBaseboard.log("히든 넣기 멈춤: #{e.message}")
        UI.messagebox(e.message)
      rescue StandardError => e
        model.abort_operation
        DabinBaseboard.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
        UI.messagebox("넣지 못했습니다.\n#{e.class}: #{e.message}")
      end
      @fit = nil
      @lock = nil
      view.invalidate
      DabinBaseboard.crumb('클릭 끝')
    end
  end

  # ---------------------------------------------------------------
  # 히든 걸레받이: 벽 아래쪽을 파고, 파인 만큼 바닥을 늘린다
  # ---------------------------------------------------------------
  module Hidden
    MMI = 1.0 / 25.4
    class Fail < StandardError; end

    def self.tr_of(path)
      tr = Geom::Transformation.new
      path.each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
      tr
    end

    def self.ents_of(model, path)
      c = path.last
      return model.entities unless c
      c.make_unique if c.respond_to?(:make_unique) && c.definition.count_used_instances > 1      # 같은 것을 여러 번 쓴 묶음이면 이것만 따로 고친다
      c.definition.entities
    end

    def self.own?(path)
      path.any? { |e| e.respond_to?(:get_attribute) && (e.get_attribute(DICT, 'base') || e.get_attribute(DICT, 'mould') || e.get_attribute(DICT, 'run')) }
    end

    def self.wpt(sg, s, off, z)
      a = sg[:a]; u = sg[:u]; n = sg[:n]
      Geom::Point3d.new(a.x.to_f + u[0] * s + n[0] * off, a.y.to_f + u[1] * s + n[1] * off, z)
    end

    # 벽 아래쪽을 [s0, s1] 구간, 높이 v, 깊이 w 만큼 판다. 벽이 여러 면 · 여러 묶음으로 이어져 있으면 면마다 나눠서 판다
    def self.carve(model, sg, v_mm, w_mm)
      raise Fail, '묶음을 고치는 중에는 넣을 수 없습니다. 묶음 밖을 클릭해 편집을 닫고 다시 해 주세요.' unless (model.active_path || []).empty?
      v = v_mm * MMI; w = w_mm * MMI
      z0 = sg[:a].z.to_f
      nw = Geom::Vector3d.new(sg[:n][0], sg[:n][1], 0)
      uw = Geom::Vector3d.new(sg[:u][0], sg[:u][1], 0)
      s = sg[:s0]; s_end = sg[:s1]
      done = 0
      400.times do
        break if s_end - s < 1.0 * MMI
        probe = [s + 1.0 * MMI, (s + s_end) / 2.0].min
        hit = model.raytest([wpt(sg, probe, 12.0 * MMI, z0 + v / 2.0), nw.reverse])
        face = hit && hit[1].last
        unless hit && face.is_a?(Sketchup::Face) && hit[0].distance(wpt(sg, probe, 0.0, z0 + v / 2.0)) < 3.0 * MMI
          s += 2.0 * MMI          # 이 자리는 벽 면이 없다 (문틀 자리 · 옆 벽을 파면서 이미 파인 모서리) → 조금 건너뛰고 다시 본다
          next
        end
        path = hit[1][0...-1]
        raise Fail, '이 자리에는 이미 걸레받이가 있습니다.' if own?(path)
        raise Fail, '잠긴 벽은 팔 수 없습니다.' if path.any? { |e| e.respond_to?(:locked?) && e.locked? }
        ents = ents_of(model, path)
        # (묶음을 따로 떼어 냈을 수 있으니 면을 다시 찾는다)
        hit = model.raytest([wpt(sg, probe, 12.0 * MMI, z0 + v / 2.0), nw.reverse])
        face = hit[1].last
        path = hit[1][0...-1]
        tr = tr_of(path)
        inv = tr.inverse
        # 이 면이 벽을 따라 어디까지 이어지는지 (꼭짓점을 벽 방향으로 잰다)
        ss = face.outer_loop.vertices.map { |vx| q = vx.position.transform(tr); (q.x.to_f - sg[:a].x.to_f) * uw.x + (q.y.to_f - sg[:a].y.to_f) * uw.y }
        zs = face.outer_loop.vertices.map { |vx| vx.position.transform(tr).z.to_f }
        t0 = [s, ss.min].max; t1 = [s_end, ss.max].min
        # 면의 맨 아래 줄 가운데 지금 자리를 지나는 줄이 있으면 그 줄 길이만큼만 판다 (문 자리 · 이미 파인 모서리를 넘어가지 않게)
        sof = lambda { |q| (q.x.to_f - sg[:a].x.to_f) * uw.x + (q.y.to_f - sg[:a].y.to_f) * uw.y }
        face.edges.each do |e|
          qa = e.start.position.transform(tr); qb = e.end.position.transform(tr)
          next unless (qa.z.to_f - z0).abs < 1.0 * MMI && (qb.z.to_f - z0).abs < 1.0 * MMI
          lo, hi = [sof.call(qa), sof.call(qb)].minmax
          next unless lo <= probe && probe <= hi
          t0 = [s, lo].max; t1 = [s_end, hi].min
          break
        end
        top = [z0 + v, zs.max].min
        if t1 - t0 < 1.0 * MMI || top - z0 < 1.0 * MMI
          s += 2.0 * MMI
          next
        end
        plane = face.plane
        loc = lambda { |ps, pz| wpt(sg, ps, 0.0, pz).transform(inv).project_to_plane(plane) }
        p1 = loc.call(t0, z0); p2 = loc.call(t1, z0); p3 = loc.call(t1, top); p4 = loc.call(t0, top)
        ctr = loc.call((t0 + t1) / 2.0, (z0 + top) / 2.0)
        want = p1.distance(p2) * p1.distance(p4)
        fn = face.normal
        lines = [[p1, p2], [p2, p3], [p3, p4], [p4, p1]].map { |a, b| ents.add_line(a, b) }.compact
        pick = lambda do
          ents.grep(Sketchup::Face).select { |f| f.normal.parallel?(fn) && [Sketchup::Face::PointInside].include?(f.classify_point(ctr)) }.min_by(&:area)
        end
        strip = pick.call
        if strip.nil? || (strip.area - want).abs > want * 0.03 + 1.0e-6
          lines.each { |e| e.find_faces if e.valid? }
          strip = pick.call
        end
        raise Fail, '벽 아래쪽을 나누지 못했습니다.' if strip.nil? || (strip.area - want).abs > want * 0.03 + 1.0e-6
        nl = nw.transform(inv)
        depth = w * nl.length.to_f
        strip.pushpull((strip.normal % nl) > 0 ? -depth : depth)
        done += 1
        extend_floor(model, sg, t0, t1, z0, v, w)
        s = t1 + 0.5 * MMI
      end
      raise Fail, '이 자리에서 벽 면을 찾지 못했습니다.' if done.zero?
      done
    end

    # 히든몰딩: 천장을 벽 옆으로 w 만큼, 위로 v 만큼 판다
    def self.carve_ceiling(model, sg, v_mm, w_mm)
      raise Fail, '묶음을 고치는 중에는 넣을 수 없습니다. 묶음 밖을 클릭해 편집을 닫고 다시 해 주세요.' unless (model.active_path || []).empty?
      v = v_mm * MMI; w = w_mm * MMI
      z0 = sg[:a].z.to_f
      up = Geom::Vector3d.new(0, 0, 1)
      look = lambda do |ps|
        h = model.raytest([wpt(sg, ps, w / 2.0, z0 - 12.0 * MMI), up])
        h && h[1].last.is_a?(Sketchup::Face) && (h[0].z.to_f - z0).abs < 3.0 * MMI ? h : nil
      end
      # 양 끝에서, 옆 벽 몰딩을 넣으면서 이미 파인 자리는 건너뛴다
      t0 = sg[:s0]; t1 = sg[:s1]
      200.times { break if t1 - t0 < 2.0 * MMI || look.call(t0 + 1.0 * MMI); t0 += 2.0 * MMI }
      200.times { break if t1 - t0 < 2.0 * MMI || look.call(t1 - 1.0 * MMI); t1 -= 2.0 * MMI }
      hit = t1 - t0 < 2.0 * MMI ? nil : look.call((t0 + t1) / 2.0)
      raise Fail, '이 자리에서 천장 면을 찾지 못했습니다. 히든몰딩은 천장이 있어야 넣을 수 있습니다.' unless hit
      path = hit[1][0...-1]
      raise Fail, '이 자리에는 이미 몰딩이 있습니다.' if own?(path)
      raise Fail, '잠긴 천장은 팔 수 없습니다.' if path.any? { |e| e.respond_to?(:locked?) && e.locked? }
      ents = ents_of(model, path)
      hit = look.call((t0 + t1) / 2.0)
      raise Fail, '이 자리에서 천장 면을 찾지 못했습니다.' unless hit
      face = hit[1].last
      tr = tr_of(hit[1][0...-1])
      inv = tr.inverse
      plane = face.plane
      zc = hit[0].z.to_f
      loc = lambda { |ps, off| wpt(sg, ps, off, zc).transform(inv).project_to_plane(plane) }
      p1 = loc.call(t0, 0.0); p2 = loc.call(t1, 0.0); p3 = loc.call(t1, w); p4 = loc.call(t0, w)
      ctr = loc.call((t0 + t1) / 2.0, w / 2.0)
      want = p1.distance(p2) * p1.distance(p4)
      fn = face.normal
      lines = [[p1, p2], [p2, p3], [p3, p4], [p4, p1]].map { |a, b| ents.add_line(a, b) }.compact
      pick = lambda do
        ents.grep(Sketchup::Face).select { |f| f.normal.parallel?(fn) && f.classify_point(ctr) == Sketchup::Face::PointInside }.min_by(&:area)
      end
      strip = pick.call
      if strip.nil? || (strip.area - want).abs > want * 0.03 + 1.0e-6
        lines.each { |e| e.find_faces if e.valid? }
        strip = pick.call
      end
      raise Fail, '천장을 벽 따라 나누지 못했습니다. (천장이 이 벽 길이만큼 한 면으로 이어져 있어야 합니다)' if strip.nil? || (strip.area - want).abs > want * 0.03 + 1.0e-6
      room = Geom::Vector3d.new(0, 0, -1).transform(inv)
      depth = v * room.length.to_f
      strip.pushpull((strip.normal % room) > 0 ? -depth : depth)
      1
    end

    # 파인 자리 밑에 바닥이 없으면, 벽 앞의 바닥을 파인 깊이만큼 벽 쪽으로 이어 붙인다 (같은 재질 · 같은 무늬 자리)
    def self.extend_floor(model, sg, t0, t1, z0, v, w)
      mid = (t0 + t1) / 2.0
      down = Geom::Vector3d.new(0, 0, -1)
      under = model.raytest([wpt(sg, mid, -w / 2.0, z0 + v / 2.0), down])
      return if under && under[0].z.to_f > z0 - 2.0 * MMI          # 바닥이 이미 벽 밑까지 깔려 있다
      hit = model.raytest([wpt(sg, mid, 20.0 * MMI, z0 + 5.0 * MMI), down])
      f2 = hit && hit[1].last
      return unless hit && f2.is_a?(Sketchup::Face) && (hit[0].z.to_f - z0).abs < 10.0 * MMI
      path = hit[1][0...-1]
      return if path.any? { |e| e.respond_to?(:locked?) && e.locked? }
      ents = ents_of(model, path)
      hit = model.raytest([wpt(sg, mid, 20.0 * MMI, z0 + 5.0 * MMI), down])
      f2 = hit[1].last
      return unless f2.is_a?(Sketchup::Face)
      tr = tr_of(hit[1][0...-1])
      inv = tr.inverse
      zf = hit[0].z.to_f
      plane = f2.plane
      pts = [[t0, 0.0], [t1, 0.0], [t1, -w], [t0, -w]].map { |ps, off| wpt(sg, ps, off, zf).transform(inv).project_to_plane(plane) }
      nf = ents.add_face(pts)
      return unless nf
      nf.reverse! if (nf.normal % f2.normal) < 0
      mat = f2.material
      nf.material = mat
      nf.back_material = f2.back_material
      if mat && mat.texture
        begin
          uvh = f2.get_UVHelper(true, false)
          map = []
          pts.each do |q|
            uvq = uvh.get_front_UVQ(q)
            map << q << Geom::Point3d.new(uvq.x / uvq.z, uvq.y / uvq.z, 0)
          end
          nf.position_material(mat, map, true)
        rescue StandardError => e
          DabinBaseboard.log("히든: 바닥 무늬 자리 맞추기 오류 #{e.class}: #{e.message}")
        end
      end
      # 원래 바닥과 이어진 줄은 숨긴다 (한 장으로 보이게)
      nf.edges.each { |e| e.hidden = true if e.faces.include?(f2) }
    rescue StandardError => e
      DabinBaseboard.log("히든: 바닥 늘리기 오류 #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
    end
  end

  # ---------------------------------------------------------------
  # 설정창: 왼쪽에 종류·치수·모양, 오른쪽에 단면 그림
  # ---------------------------------------------------------------
  module Panel
    def self.num(v)
      v.round(1).to_s.sub(/\.0$/, '')
    end

    def self.icon_data
      require 'base64'
      f = File.join(File.dirname(__FILE__), 'icon.png')
      File.exist?(f) ? 'data:image/png;base64,' + Base64.strict_encode64(File.binread(f)) : ''
    rescue StandardError
      ''
    end

    def self.html
      cur = DabinBaseboard.type
      vals = DabinBaseboard.defaults.keys.map { |id| d = id == 'base' ? DabinBaseboard.dims(id, '일자') : DabinBaseboard.dims(id); "#{id}:[#{num(d[0])},#{num(d[1])}]" }.join(',')
      hd = DabinBaseboard.dims('base', '히든')
      vals += ",hid:[#{num(hd[0])},#{num(hd[1])}]"
      oris = DabinBaseboard.defaults.keys.map { |id| "#{id}:#{DabinBaseboard.orient(id)}" }.join(',')
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none}
.head{display:flex;align-items:center;gap:10px;padding:12px 16px;background:#fff;border-bottom:1px solid #dde2ea}
.head img{width:30px;height:30px}
.head b{font-size:15px}
.head span{font-size:12px;color:#7a8494;margin-left:auto}
.wrap{display:flex;gap:14px;padding:14px 16px 0}
.form{width:232px}
.row{margin-bottom:13px}
label{display:block;font-size:12px;color:#5d6877;margin-bottom:5px;font-weight:bold}
.seg{display:flex;background:#e3e7ee;border-radius:9px;padding:3px;gap:3px}
.seg button{flex:1;border:0;background:transparent;border-radius:7px;padding:7px 0;font-size:13px;font-family:inherit;color:#4a5564;cursor:pointer;white-space:nowrap}
.seg button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.num{position:relative}
.num input{width:100%;min-width:0;font-size:15px;font-family:inherit;padding:8px 40px 8px 11px;border:1px solid #cfd5df;border-radius:9px;background:#fff;color:#1f2733;outline:none}
.num input:focus{border-color:#2f7be5;box-shadow:0 0 0 3px rgba(47,123,229,.18)}
.num i{position:absolute;right:11px;top:9px;font-style:normal;font-size:12px;color:#8a93a1}
.two{display:flex;gap:10px}
.two .row{flex:1 1 0;min-width:0}
.view{flex:1;background:#fff;border:1px solid #dde2ea;border-radius:12px;text-align:center;padding-bottom:8px}
.cap{font-size:12px;color:#7a8494;margin:9px 0 0}
#svg{cursor:pointer}
.turn{border:1px solid #cfd5df;background:#fff;border-radius:8px;font-family:inherit;font-size:12px;color:#3c4654;padding:6px 12px;cursor:pointer}
.turn:hover{border-color:#2f7be5;color:#1857c2}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:12px 16px 14px}
.foot button{min-width:92px;font-family:inherit;font-size:14px;padding:9px 0;border-radius:9px;border:1px solid #cfd5df;background:#fff;color:#3c4654;cursor:pointer}
.foot button.ok{background:#1f66d1;border-color:#1f66d1;color:#fff;font-weight:bold}
.foot button.ok:hover{background:#1857c2}
</style></head><body>
<div class="head"><img src="#{icon_data}"><b>걸레받이·몰딩</b><span>벽 선에 마우스를 올려 미리보기 → 클릭</span></div>
<div class="wrap">
  <div class="form">
    <div class="row"><label>종류</label><div class="seg" id="cat"></div></div>
    <div class="row"><label>모양</label><div class="seg" id="shp"></div></div>
    <div class="two">
      <div class="row"><label id="lv"></label><div class="num"><input id="v" type="number" min="1" max="500"><i>mm</i></div></div>
      <div class="row"><label id="lw"></label><div class="num"><input id="w" type="number" min="1" max="500"><i>mm</i></div></div>
    </div>
    <div class="row" id="dr"><label>몰딩 높이 · 벽 꼭대기에서 아래로</label><div class="num"><input id="d" type="number" min="0" max="2000" value="#{num(DabinBaseboard.drop)}"><i>mm</i></div>
      <div style="font-size:11px;color:#7a8494;margin-top:4px">천장을 아직 안 만든 벽에 쓸 때: 천장이 올 줄까지의 거리 (0 = 벽 꼭대기). 천장이 있으면 천장에 답니다.</div></div>
  </div>
  <div class="view">
    <div class="cap" id="cap"></div>
    <svg id="svg" width="250" height="236" viewBox="0 0 250 236"></svg>
    <div id="rb"><button class="turn" onclick="turn()">방향 바꾸기 (그림을 눌러도 됩니다)</button></div>
  </div>
</div>
<div class="foot"><button onclick="sketchup.cancel()">닫기</button><button class="ok" onclick="ok()">확인</button></div>
<script>
var vals={#{vals}},ori={#{oris}},cyc={flat:[0,2],minus:[0,1,2,3],hmo:[0]};
var labs={base:['높이','두께'],hid:['보이는 높이 (10 단위)','파이는 깊이 (석고보드 두께)'],hmo:['파이는 깊이 (석고보드 두께)','홈 너비 (10 단위)'],flat:['두께 (아래로)','폭 (천장 쪽)'],minus:['턱 두께','긴 면 (천장 쪽)']};
var cat='#{cur == 'base' ? 'base' : 'mould'}',mould='#{DabinBaseboard.last_mould}',bshape='#{DabinBaseboard.shape}';
function el(id){return document.getElementById(id);}
function cur(){return cat=='base'?'base':mould;}
function vk(){return (cat=='base'&&bshape=='히든')?'hid':cur();}
function seg(id,items,sel,fn){
  var h='';items.forEach(function(it){h+='<button data-k="'+it[0]+'" class="'+(it[0]==sel?'on':'')+'">'+it[1]+'</button>';});
  var box=el(id);box.innerHTML=h;
  Array.prototype.forEach.call(box.children,function(b){b.onclick=function(){fn(b.getAttribute('data-k'));};});
}
function hid(v,w){
    var i,a;
    var fl=Math.min(10,v),hw=1.5,hu=3,dn=1.5,r=0.6,q=[[-w,v-fl],[-w+1,v-fl],[-w+1,v-1],[0,v-1],[0,v-1-dn]];
    for(i=0;i<=4;i++){a=-Math.PI/2+i*Math.PI/8;q.push([hw-r+r*Math.cos(a),v-1-dn+r+r*Math.sin(a)]);}
    for(i=0;i<=4;i++){a=i*Math.PI/8;q.push([hw-r+r*Math.cos(a),v+hu-r+r*Math.sin(a)]);}
    q.push([0,v+hu]);q.push([0,v]);q.push([-w,v]);return q;
}
function prof(ty,shp,v,w){
  var p=[[0,0],[w,0]],i,a;
  if(ty=='base'&&shp=='히든'){return hid(v,w);}
  if(ty=='hmo'){return hid(w,v).map(function(q){return [q[1],q[0]];});}
  if(false){
  }
  if(ty=='base'&&shp=='라운드'){
    var r=Math.min(w*0.7,8,v*0.3);
    for(i=0;i<=12;i++){a=i*Math.PI/24;p.push([w-r+r*Math.cos(a),v-r+r*Math.sin(a)]);}
    p.push([0,v]);
  }else if(ty=='minus'){
    var thin=v*8/15,foot=w/3;
    p.push([w,v]);p.push([w-foot,v]);p.push([w-foot,thin]);p.push([0,thin]);
  }else{
    p.push([w,v]);p.push([0,v]);
  }
  if(ty!='base'){
    var d=ori[ty]||0;
    p=p.map(function(q){return d==1?[w-q[0],q[1]]:d==2?[q[1],q[0]]:d==3?[q[1],w-q[0]]:q;});
  }
  return p;
}
function turn(){
  var t=cur();if(t=='base'){return;}
  var c=cyc[t],i=c.indexOf(ori[t]||0);
  ori[t]=c[(i+1)%c.length];draw();
}
function load(){
  var t=cur();
  seg('cat',[['base','걸레받이'],['mould','몰딩']],cat,function(k){cat=k;load();});
  if(cat=='base'){seg('shp',[['일자','일자'],['라운드','라운드'],['히든','히든']],bshape,function(k){bshape=k;load();});}
  else{seg('shp',[['flat','평몰딩'],['minus','마이너스몰딩'],['hmo','히든몰딩']],mould,function(k){mould=k;load();});}
  el('lv').textContent=labs[vk()][0];el('lw').textContent=labs[vk()][1];
  el('v').value=vals[vk()][0];el('w').value=vals[vk()][1];
  el('v').step=vk()=='hid'?10:1;el('w').step=t=='hmo'?10:1;
  el('rb').style.visibility=(t=='base'||t=='hmo')?'hidden':'visible';
  el('dr').style.display=(t=='base'||t=='hmo')?'none':'block';
  el('cap').textContent=t=='base'?'단면 · 왼쪽이 벽, 아래가 바닥':'단면 · 왼쪽이 벽, 위가 천장';
  draw();
}
function dim(x1,y1,x2,y2,tx,ty,txt){
  return '<line x1="'+x1+'" y1="'+y1+'" x2="'+x2+'" y2="'+y2+'" stroke="#e0563f" stroke-width="1.2"/>'+
         '<text x="'+tx+'" y="'+ty+'" font-size="12" font-weight="bold" fill="#e0563f">'+txt+'</text>';
}
function draw(){
  var t=cur(),v=parseFloat(el('v').value),w=parseFloat(el('w').value),svg=el('svg'),o='';
  if(!(v>0)||!(w>0)){svg.innerHTML='';return;}
  vals[vk()]=[v,w];
  var ox=64,pts,k,wall='#dfe3e9',line='#8f98a6',fill='#cfe1fb',edge='#1f66d1';
  if(t=='base'){
    var oy=204;k=Math.min(170/Math.max(v,120),120/Math.max(w,40));      // 보통 크기(높이 120·두께 40 이하)에서는 그림 배율을 고정한다 → 높이를 바꾸면 세로만, 두께를 바꾸면 가로만 늘고 준다
    pts=prof(t,bshape,v,w).map(function(q){return (ox+q[0]*k).toFixed(1)+','+(oy-q[1]*k).toFixed(1);}).join(' ');
    var top=oy-v*k,right=ox+w*k,dx=Math.min(right+16,214);
    o+='<rect x="30" y="12" width="34" height="'+(oy-12)+'" fill="'+wall+'"/>';
    o+='<rect x="30" y="'+oy+'" width="206" height="16" fill="#e3d2b0"/>';
    o+='<line x1="'+ox+'" y1="12" x2="'+ox+'" y2="'+oy+'" stroke="'+line+'" stroke-width="1.5"/>';
    o+='<line x1="30" y1="'+oy+'" x2="236" y2="'+oy+'" stroke="'+line+'" stroke-width="1.5"/>';
    if(bshape=='히든'){
      // 히든: 벽이 파인 자리(흰 칸)와 그만큼 늘어난 바닥을 보여 준다. 배율은 작은 치수가 잘 보이게 크게 잡는다
      k=Math.min(150/Math.max(v,40),30/Math.max(w,8));
      pts=prof(t,bshape,v,w).map(function(q){return (ox+q[0]*k).toFixed(1)+','+(oy-q[1]*k).toFixed(1);}).join(' ');
      top=oy-v*k;
      o+='<rect x="'+(ox-w*k)+'" y="'+top+'" width="'+(w*k+1)+'" height="'+(v*k)+'" fill="#fff"/>';
      o+='<rect x="'+(ox-w*k)+'" y="'+oy+'" width="'+(w*k)+'" height="16" fill="#e3d2b0"/>';
      o+='<polygon points="'+pts+'" fill="'+fill+'" stroke="'+edge+'" stroke-width="2.2" stroke-linejoin="round"/>';
      o+=dim(ox+14,top,ox+14,oy,ox+19,(top+oy)/2+4,v);
      o+=dim(ox-w*k,top-8,ox,top-8,ox-w*k,top-13,w);
    }else{
    o+='<polygon points="'+pts+'" fill="'+fill+'" stroke="'+edge+'" stroke-width="2.2" stroke-linejoin="round"/>';
    o+=dim(dx,top,dx,oy,dx+5,(top+oy)/2+4,v);
    o+=dim(ox,top-8,right,top-8,ox,top-13,w);
    }
  }else{
    var cy=44,tall=(ori[t]||0)>=2,ev=tall?w:v,eh=tall?v:w;k=Math.min(125/Math.max(ev,60),125/Math.max(eh,60));
    if(t=='hmo'){cy=70;k=Math.min(40/Math.max(v,8),150/Math.max(w,40));}
    o+='<rect x="30" y="12" width="206" height="'+(cy-12)+'" fill="'+wall+'"/>';
    o+='<rect x="30" y="12" width="34" height="204" fill="#d3d8e0"/>';
    o+='<line x1="'+ox+'" y1="'+cy+'" x2="'+ox+'" y2="216" stroke="'+line+'" stroke-width="1.5"/>';
    o+='<line x1="'+ox+'" y1="'+cy+'" x2="236" y2="'+cy+'" stroke="'+line+'" stroke-width="1.5"/>';
    pts=prof(t,'',v,w).map(function(q){return (ox+q[0]*k).toFixed(1)+','+(cy+q[1]*k).toFixed(1);}).join(' ');
    if(t=='hmo'){o+='<rect x="'+ox+'" y="'+(cy-v*k)+'" width="'+(w*k)+'" height="'+(v*k+1)+'" fill="#fff"/>';}
    o+='<polygon points="'+pts+'" fill="'+fill+'" stroke="'+edge+'" stroke-width="2.2" stroke-linejoin="round"/>';
    var bot=cy+ev*k,rt=ox+eh*k,ddx=Math.min(rt+14,218);
    if(t=='hmo'){
      o+=dim(ox,cy+16,rt,cy+16,ox,cy+31,w);
      o+=dim(rt+26,cy-v*k,rt+26,cy,rt+31,cy-v*k/2+4,v);
    }else{
    o+=dim(ddx,cy,ddx,bot,ddx+5,(cy+bot)/2+4,ev);
    o+=dim(ox,bot+10,rt,bot+10,ox,bot+25,eh);
    }
  }
  svg.innerHTML=o;
}
function ok(){var t=cur();sketchup.apply(t,el('v').value,el('w').value,bshape,ori[t]||0,el('d').value);}
el('svg').addEventListener('click',turn);
['v','w'].forEach(function(id){el(id).addEventListener('input',draw);el(id).addEventListener('change',draw);});
document.addEventListener('keydown',function(e){if(e.key=='Enter'){ok();}if(e.key=='Escape'){sketchup.cancel();}});
load();
</script></body></html>
      HTML
    end

    def self.show
      # 이미 떠 있으면 다시 만들지 않는다 (깜빡이지 않게)
      if @dlg && @dlg.visible?
        @dlg.bring_to_front
        return
      end
      @dlg = UI::HtmlDialog.new(dialog_title: '걸레받이·몰딩', preferences_key: 'DabinBaseboardPanel4',
                                width: 590, height: 590, resizable: true,
                                style: UI::HtmlDialog::STYLE_UTILITY)
      dlg = @dlg
      dlg.add_action_callback('apply') do |_ctx, tyv, vv, wv, sv, ov, dv|
        v = vv.to_f; w = wv.to_f; t = tyv.to_s
        d = dv.to_f
        if DabinBaseboard.types.none? { |a| a[0] == t }
          UI.messagebox('종류를 골라 주세요.')
        elsif v < 1 || v > 500 || w < 1 || w > 500
          UI.messagebox('치수는 1~500 사이로 넣어 주세요.')
        else
          kv, kw = DabinBaseboard.keys(t, sv.to_s)
          v = [(v / 10.0).round * 10.0, 10.0].max if DabinBaseboard.hidden?(t, sv.to_s)      # 히든은 높이 10 단위
          w = [(w / 10.0).round * 10.0, 10.0].max if t == 'hmo'                               # 히든몰딩은 홈 너비 10 단위
          Sketchup.write_default(DICT, 'type', t)
          Sketchup.write_default(DICT, 'mould_type', t) if t != 'base'
          Sketchup.write_default(DICT, kv, v)
          Sketchup.write_default(DICT, kw, w)
          Sketchup.write_default(DICT, 'shape', sv.to_s) if DabinBaseboard.shapes.include?(sv.to_s)
          Sketchup.write_default(DICT, "o_#{t}", ov.to_i) if t != 'base' && (0..3).cover?(ov.to_i)
          Sketchup.write_default(DICT, 'drop', d) if t != 'base' && d >= 0 && d <= 2000
          # 창은 닫지 않는다: 치수를 바꿔 확인을 누르면 그 설정으로 바로 이어서 넣는다
          Sketchup.active_model.select_tool(BaseTool.new)
          Sketchup.focus if Sketchup.respond_to?(:focus)
        end
      end
      dlg.add_action_callback('cancel') { |_ctx| dlg.close }
      dlg.set_html(html)
      dlg.center
      dlg.show
    end
  end

  # 버튼: 설정창(종류·치수·단면 그림)을 띄우고, 확인하면 도구 시작
  # 목공 루비의 [걸레받이] · [몰딩] 버튼으로 연 것인가: 그렇게 넣은 조각에는 표시를 해 둔다 → 제안서의 목공 쪽에 나온다.
  #   걸레받이·몰딩 버튼으로 직접 넣은 것은 표시하지 않는다 (제안서에 예전처럼 나온다)
  def self.wood?
    @wood ? true : false
  end

  # cat = 'base'(걸레받이) / 'mould'(몰딩): 그 종류로 맞춰서 연다
  def self.start_wood(cat)
    @wood_next = true
    Sketchup.write_default(DICT, 'type', cat.to_s == 'mould' ? last_mould : 'base')
    start
  end

  def self.start
    @wood = @wood_next ? true : false
    @wood_next = false
    Panel.show
  rescue StandardError => e
    log("설정창 오류: #{e.class}: #{e.message}")
    UI.messagebox("설정창을 열지 못했습니다.\n#{e.message}")
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('걸레받이·몰딩')
    cmd = UI::Command.new('걸레받이·몰딩 넣기') { DabinBaseboard.start }
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '걸레받이·몰딩 넣기'
    cmd.status_bar_text = '종류와 치수를 고른 뒤, 벽과 바닥(천장)이 만나는 선에 마우스를 올려 클릭하면 생깁니다.'
    menu.add_item(cmd)
    menu.add_item('같은 설정으로 바로 넣기') { Sketchup.active_model.select_tool(DabinBaseboard::BaseTool.new) }
    tb = UI::Toolbar.new('걸레받이')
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

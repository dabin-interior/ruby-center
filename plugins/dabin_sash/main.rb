# encoding: UTF-8
# 다빈 샤시: 샤시 종류와 비율을 정하고, 개구부의 한 꼭짓점과 대각선 꼭짓점을 클릭하면 그 크기·비율에 맞춘 샤시가 생긴다.
#   - 샤시 소스(src/sash_all.skp 안의 샤시들)를 통째로 늘리지 않는다. 유리가 있는 빈 구간만 늘이거나 줄여서
#     틀·창짝 프레임 굵기, 손잡이·크리센트 크기가 그대로 남는다.
#   - 비율은 창짝 폭의 비율 (1:1, 1:2, 1:2:1 …). 숫자 개수가 짝 수가 된다 (2개면 2짝 소스, 3개면 3짝 소스를 쓴다).
#   - Tab: 실내·실외 방향 뒤집기 / 스페이스·Esc: 끄기
require 'sketchup.rb'
require 'json'

module DabinSash
  DICT = 'DabinSash' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)
  SRC0 = File.join(File.dirname(__FILE__), 'src', 'sash_all.skp') unless defined?(SRC0)
  INTO_ROOM = 10.0     # 샤시 실내 쪽 면이 클릭한 벽 면보다 집 안쪽으로 나오는 깊이 (mm)
  SMALL_H = 1200.0     # 개구부 높이가 이 이하이거나
  SMALL_W = 800.0      # 폭이 이 이하이면 '작은 창': 앞 창에도 작은 손잡이를 단다
  GAP = 120.0          # 꼭짓점이 이만큼(mm) 넘게 비어 있는 구간을 '늘일 수 있는 구간(유리 자리)'으로 본다
  # 종류 → 짝 수(비율의 숫자 개수) → 소스 파일 안의 [그룹 이름, 대략의 폭(mm)]. 크기만 다르고 구조가 같은 것은 하나만 쓴다
  KINDS = {
    '이중창' => { 2 => ['샤시 이중창', 1813], 3 => ['샤시 거실 대창 이중창', 3320] },
    '단창' => { 2 => ['샤시 단창', 1400], 3 => ['샤시 단창', 2854] },
    '분합창' => { 2 => ['샤시 분합창 단창', 1809], 3 => ['샤시 분합창 단창', 3668] },
    '단창 1짝' => { 1 => ['샤시 단창', 1001] },
    '루버창' => { 1 => ['루버창_닫힘', 800] }
  }.freeze

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  def self.kind
    k = Sketchup.read_default(DICT, 'kind', '이중창').to_s
    KINDS.key?(k) ? k : '이중창'
  end

  # 비율 글자 → 숫자들. '1:2:1' → [1.0, 2.0, 1.0]
  def self.parse(text)
    a = text.to_s.split(/[^0-9.]+/).reject(&:empty?).map(&:to_f)
    a.empty? || a.any? { |v| v <= 0 } || a.size > 6 ? nil : a
  end

  def self.ratio
    parse(Sketchup.read_default(DICT, 'ratio', '1:1')) || [1.0, 1.0]
  end

  def self.ratio_text
    ratio.map { |v| v == v.round ? v.round.to_s : v.to_s }.join(':')
  end

  # 지금 설정으로 쓸 소스: [그룹 이름, 폭, 짝 수]. 없으면 nil 과 이유
  def self.pick
    k = kind
    n = KINDS[k].key?(1) ? 1 : ratio.size
    spec = KINDS[k][n]
    return [nil, "#{k}은(는) #{n}짝 소스가 없습니다 (있는 것: #{KINDS[k].keys.map { |x| "#{x}짝" }.join(', ')})"] unless spec
    [[spec[0], spec[1], n], nil]
  end

  module Core
    def self.inst?(e)
      e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
    end

    # 소스 파일을 이 모델로 불러와, 이름과 폭이 맞는 샤시 그룹을 찾는다
    def self.source(model, name, width)
      tag = "sash_t#{TIDY}.skp"
      d = model.definitions.find { |x| x.valid? && x.get_attribute(DICT, 'src') == tag }
      unless d
        begin
          copy = File.join(File.dirname(SRC0), tag)       # 판마다 새 이름의 사본을 불러온다 (전에 다듬어 둔 것과 섞이지 않게)
          unless File.exist?(copy) && File.size(copy) == File.size(SRC0)
            require 'fileutils'
            FileUtils.cp(SRC0, copy)
          end
          d = model.definitions.load(copy)
          d.set_attribute(DICT, 'src', tag)
        rescue StandardError
          d = nil        # 샤시 소스 파일 자체를 열어 둔 상태면 스케치업이 같은 파일을 불러오지 못한다 → 열려 있는 모델에서 바로 찾는다
        end
      end
      cands = (d ? d.entities : model.entities).select { |e| inst?(e) && e.name == name && !e.get_attribute(DICT, 'sash') }
      raise(d ? "소스 파일에서 '#{name}' 을(를) 찾지 못했습니다." : '샤시 소스를 이 파일로 불러오지 못했습니다') if cands.empty?
      best = cands.min_by { |e| ((e.bounds.width.to_f / MM) - width).abs }
      tidy(best.definition, true) if d            # 루비에 든 소스 사본만 다듬는다 (열려 있는 원본 파일의 샤시는 건드리지 않는다)
      @loaded = !d.nil?
      best
    end

    # 설정창에 보여 줄 샤시 그림: 소스에서 한 번 뽑아 thumbs 폴더에 두고 다시 쓴다. 돌려주는 값: 그림 내용(base64) 또는 nil
    def self.thumb(model, spec)
      dir = File.join(File.dirname(__FILE__), 'thumbs')
      Dir.mkdir(dir) unless File.directory?(dir)
      path = File.join(dir, "sash_#{spec[1]}_#{spec[2]}_t#{TIDY}b.png")
      unless File.exist?(path) && File.size(path) > 200
        g = source(model, spec[0], spec[1])
        g.definition.refresh_thumbnail if g.definition.respond_to?(:refresh_thumbnail)      # 색을 뺀 지금 모습으로 다시 찍는다
        g.definition.save_thumbnail(path)
      end
      File.exist?(path) && File.size(path) > 200 ? [File.binread(path)].pack('m0') : nil
    rescue StandardError => e
      DabinSash.log("그림 만들기 오류: #{e.class}: #{e.message}")
      nil
    end

    TIDY = 15               # 소스 다듬기 판 번호 (다듬는 방법을 바꾸면 올린다)
    BODY = %w[frame frame2 white].freeze      # 틀·창짝 몸통에 입혀 둔 색 이름
    WIDE = 45.0            # 앞면 폭이 이 값(mm) 이상이면 틀·창짝 대의 앞면으로 보고 칠해지는 면으로 둔다
    WHITE = '샤시 흰색'    # 칠해지지 않는 속(레일 안쪽 등)에 입히는 흰색 플라스틱

    def self.last_stat
      @last_stat
    end

    def self.white(model)
      model.materials[WHITE] || begin
        w = model.materials.add(WHITE)
        w.color = Sketchup::Color.new(250, 250, 250)
        w
      end
    end

    # 소스 다듬기 (샤시 하나를 통째로 놓고 본다)
    # ① 몸통 면 가운데 실내에서 정면으로 봤을 때 보이는 면만(유리 너머로 보이는 것 포함) 기본색(=칠해지는 면)으로 두고, 가려진 속 면은 흰색 플라스틱으로 한다
    #    레일 안쪽·실리콘·손잡이·유리 색은 그대로 둔다
    # ② 거의 한 면인 곳을 가로지르는 살짝 비뚠 사선을 안 보이게 한다 (꼭짓점은 옮기지 않는다)
    def self.tidy(top, mark, stat = Hash.new(0))
      return stat if mark && top.get_attribute(DICT, 'tidy') == TIDY
      model = top.model
      recs = []; clear = []; seen = {}
      walk = lambda do |d, tr, inh|
        unless seen[d]
          seen[d] = true
          d.entities.grep(Sketchup::Edge).each do |e|
            next if e.soft? || e.faces.size != 2
            v = e.end.position - e.start.position
            len = v.length.to_f
            next if len < 5 * MM
            mx = [v.x.abs, v.y.abs, v.z.abs].max / len
            next unless mx >= 0.9994 && mx < 0.99999999 && Math.sin(Math.acos(mx)) * len > 0.05 * MM
            f1, f2 = e.faces
            next unless f1.material == f2.material && f1.normal.angle_between(f2.normal) < 0.035
            e.soft = true; e.smooth = true
            stat[:erased] += 1
          end
        end
        d.entities.each do |e|
          if e.is_a?(Sketchup::Face)
            mat = e.material
            recs << { f: e, tr: tr, body: (mat ? BODY.include?(mat.name) : inh), clear: (mat && mat.alpha < 0.99) }
          elsif inst?(e)
            im = e.material
            ib = im ? BODY.include?(im.name) : inh
            b = e.definition.bounds
            if [b.width, b.height, b.depth].max.to_f < 400 * MM        # 손잡이 같은 잔 부속: 색을 건드리지 않고, 가리는 것으로도 치지 않는다
              next
            end
            clear << e if im && BODY.include?(im.name)
            walk.call(e.definition, tr * e.transformation, ib)
          end
        end
      end
      walk.call(top, Geom::Transformation.new, false)
      # 칠해지는 면: 실내 쪽을 보는 몸통 앞면 가운데 폭이 넓은 면 (틀 앞면 60, 창짝 대 100). 폭이 좁은 앞면(레일 턱 30 등)은 속으로 본다.
      # 앞 창·뒤 창, 안쪽 창·바깥 창 가리지 않고 창짝 대의 앞면은 모두 칠해진다.
      vis = {}
      recs.each do |r|
        n = r[:f].normal.transform(r[:tr])
        next if n.length.to_f < 1e-9
        n.normalize!
        r[:n] = n
        next unless r[:body]
        vis[r[:f]] = false unless vis.key?(r[:f])
        next if n.y > -0.85
        half = r[:f].outer_loop.edges.map { |e| e.length.to_f }.inject(0.0, :+) / 2.0
        vis[r[:f]] = true if half > 0 && r[:f].area / half >= WIDE * MM
      end
      # 칠해지는 앞면에 바로 붙은 옆면(틀 바깥 옆면, 창짝 옆면)도 같이 칠해진다 — 필름이 모서리를 감아 넘어가는 면
      grow = lambda do |from|
        recs.select do |r|
          r[:body] && vis[r[:f]] == false && r[:n] && r[:n].y < 0.15 &&        # 뒤를 보는 면은 빼고, 옆면과 비스듬한 모서리 면
            r[:f].edges.any? { |e| e.faces.any? { |g| !g.equal?(r[:f]) && from[g] } }
        end
      end
      painted = {}
      vis.each { |f, show| painted[f] = true if show }
      first = grow.call(painted)
      first.each { |r| vis[r[:f]] = true }
      # 앞면과 옆면 사이가 둥글게 굴려져 있으면 그 좁은 굴림 면을 건너서 옆면까지 간다 (한 번만)
      narrow = {}
      first.each do |r|
        long = r[:f].edges.map { |e| e.length.to_f }.max
        narrow[r[:f]] = true if long > 0 && r[:f].area / long < 6 * MM
      end
      grow.call(narrow).each { |r| vis[r[:f]] = true }
      vis.each { |_f, show| stat[show ? :paint : :inner] += 1 }
      # 틀·창짝의 색을 모두 뺀다 (유리처럼 비치는 것과 손잡이 같은 잔 부속은 그대로 둔다): 샤시 묶음에 색을 한 번 칠하면 틀·창짝·속이 다 칠해진다
      strip(top, {})
      top.set_attribute(DICT, 'tidy', TIDY) if mark
      @last_stat = stat
      stat
    end

    # d 와 그 속의 모든 면·덩어리에서 색을 뺀다. 비치는 재질(유리)은 그대로
    def self.strip(d, seen)
      return if seen[d]
      seen[d] = true
      # 유리는 창밖이 또렷이 보이게 맑게 한다 (불투명도 25% 까지만)
      glass = lambda do |m|
        next false unless m && m.alpha < 0.99
        m.alpha = 0.25 if m.alpha > 0.25
        true
      end
      d.entities.each do |e|
        if e.is_a?(Sketchup::Face)
          e.material = nil unless e.material.nil? || glass.call(e.material)
          e.back_material = nil unless e.back_material.nil? || glass.call(e.back_material)
        elsif inst?(e)
          b = e.definition.bounds
          next if [b.width, b.height, b.depth].max.to_f < 400 * MM        # 손잡이·잠금장치 같은 잔 부속(KCC 손잡이 등)은 제품 색·무늬 그대로 둔다
          e.material = nil unless e.material.nil? || glass.call(e.material)
          strip(e.definition, seen)
        end
      end
    end

    # 속에 든 덩어리까지 모두 따로 떼어 낸다 (원본 소스와 같은 정의를 나눠 쓰지 않게)
    def self.detach(ents)
      ents.each do |e|
        next unless inst?(e)
        e.make_unique
        detach(e.definition.entities)
      end
    end

    # 틀·창짝만 본 앞뒤(깊이) 범위. 손잡이처럼 작은 부속(400 미만)은 빼고 잰다 → [앞, 뒤]
    def self.depth(ents, tr, acc = [nil, nil])
      ents.each do |e|
        if e.is_a?(Sketchup::Edge)
          e.vertices.each do |v|
            y = v.position.transform(tr).y.to_f
            acc[0] = y if acc[0].nil? || y < acc[0]
            acc[1] = y if acc[1].nil? || y > acc[1]
          end
        elsif inst?(e)
          b = e.definition.bounds
          next if [b.width, b.height, b.depth].max.to_f < 400 * MM
          depth(e.definition.entities, tr * e.transformation, acc)
        end
      end
      acc
    end

    def self.each_vertex(ents, tr, &blk)
      ents.grep(Sketchup::Edge).flat_map(&:vertices).uniq.each { |v| blk.call(v.position.transform(tr)) }
      ents.each { |e| each_vertex(e.definition.entities, tr * e.transformation, &blk) if inst?(e) }
    end

    # 한 방향(0: 폭 x, 2: 높이 z)에서 꼭짓점이 모여 있는 묶음(틀·프레임)과 그 사이 빈 구간(유리 자리)을 찾는다
    def self.bands(vals)
      s = vals.sort
      cl = [[s[0], s[0]]]
      s.each do |v|
        if v - cl[-1][1] > GAP * MM
          cl << [v, v]
        else
          cl[-1][1] = v
        end
      end
      # 폭이 80 도 안 되는 묶음은 틀이 아니라 유리 위에 떠 있는 잔 표시(선·작은 면)다 → 틀로 치지 않는다 (맨 끝 둘은 남긴다)
      cl.each_with_index.select { |c, i| i.zero? || i == cl.size - 1 || c[1] - c[0] >= 80.0 * MM }.map(&:first)
    end

    def self.analyze(ents)
      xs = []; zs = []; bb = Geom::BoundingBox.new
      each_vertex(ents, Geom::Transformation.new) { |q| xs << q.x.to_f; zs << q.z.to_f; bb.add(q) }
      raise '샤시 소스에 선이 없습니다.' if xs.empty?
      { bb: bb, xc: bands(xs), zc: bands(zs) }
    end

    # 묶음(cl)들의 새 자리를 정해 빈 구간마다 늘일 양을 구한다. 돌려주는 값: [[구간 시작, 구간 끝, 늘일 양], …]
    # 폭: 비율에 맞춰 가운데 묶음(창짝이 만나는 자리)들의 중심을 옮긴다. 높이: 빈 구간 크기에 비례해 나눈다
    def self.plan(cl, total, ratio)
      zones = cl.each_cons(2).map { |a, b| [a[1], b[0]] }
      zones = [[cl[0][0], cl[-1][1]]] if zones.empty?      # 빈 구간이 없으면(루버처럼 촘촘한 것) 전체를 고르게 늘인다
      src = cl[-1][1] - cl[0][0]
      if ratio && ratio.size == zones.size && zones.size > 1
        sum = ratio.inject(:+)
        acc = 0.0
        starts = [0.0]                                   # 묶음마다 새 시작 자리 (왼쪽 끝을 0 으로)
        cl[1...-1].each_with_index do |c, i|
          acc += ratio[i]
          starts << total * acc / sum - (c[1] - c[0]) / 2.0
        end
        starts << total - (cl[-1][1] - cl[-1][0])
        nws = zones.each_index.map { |i| starts[i + 1] - (starts[i] + (cl[i][1] - cl[i][0])) }
        if nws.min < 30.0 * MM              # 좁은 창: 틀 굵기는 그대로 두고, 남는 유리 자리를 비율대로 나눈다
          glass = total - cl.map { |c| c[1] - c[0] }.inject(:+)
          nws = ratio.map { |r| glass * r / sum }
          raise '이 크기·비율로는 창짝 하나가 너무 좁아집니다.' if nws.min < 20.0 * MM
        end
        zones.each_with_index.map { |z, i| [z[0], z[1], nws[i] - (z[1] - z[0])] }
      else
        zsum = zones.map { |z| z[1] - z[0] }.inject(:+)
        d = total - src
        raise '이 크기로는 너무 작아 만들 수 없습니다.' if zsum + d < 30.0 * MM * zones.size
        zones.map { |z| [z[0], z[1], d * (z[1] - z[0]) / zsum] }
      end
    end

    # 자리 v 가 얼마나 밀리는가 (구간 안에 있으면 비례해서)
    def self.move(zones, v)
      s = 0.0
      zones.each do |a, b, d|
        if v >= b then s += d
        elsif v > a then s += d * (v - a) / (b - a)
        end
      end
      s
    end

    # 덩어리 속까지 들어가며 꼭짓점을 민다. 통째로 같은 만큼 밀리는 덩어리(손잡이 등)는 모양을 건드리지 않고 자리만 옮긴다
    def self.stretch(ents, tr, zx, zz, stat)
      inv = tr.inverse
      mv = []; vs = []
      # 원·호로 묶인 선은 먼저 낱선으로 푼다. 묶인 채로 꼭짓점을 밀면 스케치업이 원의 크기를 바꿔 버려 모양이 망가진다
      ents.grep(Sketchup::Edge).each { |e| e.explode_curve if e.valid? && e.curve }
      ents.grep(Sketchup::Edge).flat_map(&:vertices).uniq.each do |vt|
        q = vt.position.transform(tr)
        dx = move(zx, q.x.to_f); dz = move(zz, q.z.to_f)
        next if dx.abs < 1.0e-6 && dz.abs < 1.0e-6
        mv << vt
        # 옮길 양은 '옮긴 뒤 자리 − 지금 자리'로 구한다 (배율이 걸린 덩어리 안에서도 정확하게)
        vs << (Geom::Point3d.new(q.x + dx, q.y, q.z + dz).transform(inv) - vt.position)
      end
      ents.transform_by_vectors(mv, vs) unless mv.empty?
      stat[:verts] += mv.size
      ents.to_a.each do |e|
        next unless e.valid? && inst?(e)
        t2 = tr * e.transformation
        b = e.definition.bounds
        ss = (0..7).map { |i| q = b.corner(i).transform(t2); [move(zx, q.x.to_f), move(zz, q.z.to_f)] }
        if ss.all? { |s| (s[0] - ss[0][0]).abs < 1.0e-6 && (s[1] - ss[0][1]).abs < 1.0e-6 }
          unless ss[0][0].abs < 1.0e-6 && ss[0][1].abs < 1.0e-6
            lo = e.transformation.origin
            ro = lo.transform(tr)
            e.transform!(Geom::Transformation.translation(Geom::Point3d.new(ro.x + ss[0][0], ro.y, ro.z + ss[0][1]).transform(inv) - lo))
            stat[:moved] += 1
          end
        else
          e.make_unique
          stat[:split] += 1
          stretch(e.definition.entities, tr * e.transformation, zx, zz, stat)
        end
      end
    end

    # fit: { o: 왼쪽 아래 꼭짓점(월드), x: 폭 방향, y: 벽 속으로 들어가는 방향, w:, h: }  flip: 실내·실외 뒤집기
    # 개구부 옆 벽의 두께: 개구부 양옆 벽 속에서 벽 반대쪽 면까지 잰다 (못 재면 nil)
    def self.wall_thick(model, fit)
      up = Geom::Vector3d.new(0, 0, 1)
      ds = []
      [-30.0 * MM, fit[:w] + 30.0 * MM].each do |dx|
        [0.3, 0.7].each do |k|
          s = fit[:o].offset(fit[:x], dx).offset(up, fit[:h] * k).offset(fit[:y], 1.0 * MM)
          hit = model.raytest([s, fit[:y]], true)
          next unless hit
          d = s.distance(hit[0]).to_f + 1.0 * MM
          ds << d if d >= 50.0 * MM && d <= 600.0 * MM
        end
      end
      ds.min
    rescue StandardError
      nil
    end

    # 작은 창: 앞 창의 큰 손잡이를 빼고, 뒤 창에 달린 작은 손잡이와 같은 것을 같은 높이로 단다 (뒤 창 손잡이는 그대로).
    #   작은 손잡이가 없는 샤시(단창 등)는 건드리지 않는다. 돌려주는 값: 바꾼 개수
    def self.small_handles(ents)
      box = lambda do |e|
        bb = Geom::BoundingBox.new
        8.times { |i| bb.add(e.definition.bounds.corner(i).transform(e.transformation)) }
        bb
      end
      hs = ents.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }.map { |e| [e, box.call(e)] }
      hs = hs.select { |_e, b| d = [b.width, b.height, b.depth]; d.max < 400.0 * MM && d.min > 5.0 * MM }
      big = hs.select { |_e, b| b.depth >= 250.0 * MM }                              # 세로 250 이상 = 큰 손잡이
      small = hs.select { |_e, b| b.depth >= 100.0 * MM && b.depth < 250.0 * MM }    # 세로 100~250 = 작은 손잡이
      return 0 if big.empty? || small.empty?
      avg = lambda { |l| l.map { |_e, b| b.center.y.to_f }.inject(:+) / l.size }
      room_neg = avg.call(big) < avg.call(small)                                     # 큰 손잡이(앞 창)가 있는 쪽이 집 안쪽
      n = 0
      big.each do |e, b|
        se, sb = small.min_by { |_x, q| (q.center.x - b.center.x).abs }
        dy = room_neg ? b.max.y - sb.max.y : b.min.y - sb.min.y                      # 창짝에 붙는 면을 맞춘다
        t = Geom::Transformation.translation(Geom::Vector3d.new(b.center.x - sb.center.x, dy, 0)) * se.transformation
        ni = ents.add_instance(se.definition, t)
        ni.material = se.material
        ni.layer = se.layer
        ni.name = se.name
        e.erase!
        n += 1
      end
      n
    end

    def self.build(model, fit, flip)
      spec, why = DabinSash.pick
      raise why unless spec
      srcg = source(model, spec[0], spec[1])
      g = model.active_entities.add_group
      inst = g.entities.add_instance(srcg.definition, srcg.transformation)
      inst.make_unique
      unless @loaded            # 원본 파일에서 바로 가져온 경우: 사본을 통째로 떼어 낸 뒤 사본만 다듬는다
        detach(inst.definition.entities)
        tidy(inst.definition, false)
      end
      info = analyze(g.entities)
      bb = info[:bb]
      zx = plan(info[:xc], fit[:w], spec[2] > 1 ? DabinSash.ratio : nil)
      zz = plan(info[:zc], fit[:h], nil)
      stat = { verts: 0, moved: 0, split: 0 }
      stretch(g.entities, Geom::Transformation.new, zx, zz, stat)
      swapped = (fit[:h] <= SMALL_H * MM || fit[:w] <= SMALL_W * MM) ? small_handles(inst.definition.entities) : 0
      DabinSash.log("작은 창: 앞 창 큰 손잡이 #{swapped}개를 뒤 창의 작은 손잡이로 바꿈") if swapped > 0
      # 늘인 뒤의 상자: x0..x0+w, y0..y1, z0..z0+h 를 개구부 자리로 옮긴다
      up = Geom::Vector3d.new(0, 0, 1)
      x0 = bb.min.x.to_f; z0 = bb.min.z.to_f
      y0, y1 = depth(g.entities, Geom::Transformation.new)      # 손잡이는 빼고 틀 면을 기준으로 맞춘다
      y0 ||= bb.min.y.to_f; y1 ||= bb.max.y.to_f
      # 분합창: 벽이 샤시보다 얇으면 샤시 깊이를 벽 두께에 맞춰 줄인다 (집 안쪽으로 나오는 10 은 그대로, 뒤쪽은 벽 바깥 면에 맞춘다)
      if spec[0].to_s.include?('분합')
        th = wall_thick(model, fit)
        want = th ? th + INTO_ROOM * MM : nil
        if want && (y1 - y0) > want + 1.0 * MM
          k = want / (y1 - y0)
          g.entities.transform_entities(Geom::Transformation.scaling(Geom::Point3d.new(0, y0, 0), 1.0, k, 1.0), g.entities.to_a)
          DabinSash.log("분합창 깊이 줄임: 벽 두께 #{(th / MM).round} → 샤시 깊이 #{((y1 - y0) / MM).round} 를 #{(want / MM).round} 로")
          y1 = y0 + want
        else
          DabinSash.log("분합창 깊이 그대로: 벽 두께 #{th ? (th / MM).round : '못 잼'}, 샤시 깊이 #{((y1 - y0) / MM).round}")
        end
      end
      xa = fit[:x]; ya = fit[:y]
      base = fit[:o].offset(ya, -INTO_ROOM * MM)       # 벽 면에서 집 안쪽으로 10 나온 자리에서 시작해 벽 속으로 들어간다
      if flip                       # 뒤집기: 같은 자리에서 앞뒤만 바꾼다 (세로축으로 반 바퀴)
        o = base.offset(xa, fit[:w]).offset(ya, y1 - y0)
        xa = xa.reverse; ya = ya.reverse
      else
        o = base
      end
      org = o.offset(xa, -x0).offset(ya, -y0).offset(up, -z0)
      g.transformation = model.edit_transform.inverse * Geom::Transformation.axes(org, xa, ya, up)
      g.name = spec[0]
      g.set_attribute(DICT, 'sash', true)
      r = lambda { |v| (v / MM).round }
      DabinSash.log("만듦: #{DabinSash.kind} #{spec[2]}짝 비율 #{DabinSash.ratio_text} | 자리 #{r.call(fit[:w])}×#{r.call(fit[:h])} (소스 '#{spec[0]}' #{r.call(bb.width)}×#{r.call(bb.depth)}, 깊이 #{r.call(bb.height)}) | 폭 묶음 #{info[:xc].map { |a, b| "#{r.call(a - x0)}~#{r.call(b - x0)}" }.join(' ')} 늘림 #{zx.map { |z| r.call(z[2]) }.inspect} | 높이 묶음 #{info[:zc].size} 늘림 #{zz.map { |z| r.call(z[2]) }.inspect} | 민 꼭짓점 #{stat[:verts]} 옮긴 부속 #{stat[:moved]} 속까지 늘인 덩어리 #{stat[:split]}")
      g
    end
  end

  class Tool
    @@cursor = nil unless defined?(@@cursor)

    def activate
      @ip = Sketchup::InputPoint.new
      @ip1 = Sketchup::InputPoint.new
      @p1 = nil; @fit = nil; @msg = nil
      @flip = Sketchup.read_default(DICT, 'flip', false) == true
      @done = false
      Panel.show(self)
      help
    end

    def deactivate(view)
      @done = true          # 스페이스 등으로 도구에서 나가도 설정창은 그대로 둔다 (닫는 것은 창의 X 로만)
      Panel.release(self)
      view.invalidate
    end

    def resume(view)
      help
      view.invalidate
    end

    def closed
      Sketchup.active_model.select_tool(nil) unless @done
    end

    def help
      step = @p1 ? '대각선 꼭짓점을 클릭하세요' : '개구부의 한 꼭짓점을 클릭하세요'
      Sketchup.status_text = "샤시 #{DabinSash.kind} #{DabinSash.ratio_text}: #{step}. Tab: 실내·실외 뒤집기#{@msg ? " — #{@msg}" : ''}"
    end

    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        File.exist?(ic) ? UI.create_cursor(ic, 3, 3) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    def onCancel(_reason, view)
      if @p1
        @p1 = nil; @fit = nil; @msg = nil
        help
        view.invalidate
      else
        view.model.select_tool(nil)
      end
    end

    # 두 꼭짓점으로 개구부를 읽는다: 폭 방향(가로), 높이, 벽 속 방향(보는 쪽에서 멀어지는 쪽)
    def fit_of(view, a, b)
      up = Geom::Vector3d.new(0, 0, 1)
      hv = Geom::Vector3d.new(b.x - a.x, b.y - a.y, 0)
      w = hv.length.to_f; h = (b.z - a.z).abs.to_f
      if w < 200.0 * MM || h < 200.0 * MM
        @msg = '세워진 개구부의 대각선 꼭짓점을 클릭해 주세요 (가로·세로 200 이상)'
        return nil
      end
      hv.normalize!
      ya = up.cross(hv)
      o = Geom::Point3d.new(a.x, a.y, [a.z, b.z].min)
      if ya % view.camera.direction < 0          # 벽 속 방향이 보는 쪽을 향하면 반대쪽 꼭짓점에서 시작한다
        hv = hv.reverse; ya = ya.reverse
        o = Geom::Point3d.new(b.x, b.y, [a.z, b.z].min)
      end
      @msg = nil
      { o: o, x: hv, y: ya, w: w, h: h }
    end

    def onMouseMove(_flags, x, y, view)
      if @p1
        @ip.pick(view, x, y, @ip1)
      else
        @ip.pick(view, x, y)
      end
      @fit = @p1 && @ip.valid? ? fit_of(view, @p1, @ip.position) : nil
      view.tooltip = @ip.tooltip if @ip.valid?
      help
      view.invalidate
    end

    def onKeyDown(key, _repeat, _flags, view)
      return false unless key == 9
      @flip = !@flip
      Sketchup.write_default(DICT, 'flip', @flip)
      view.invalidate
      true
    end

    def onLButtonDown(_flags, x, y, view)
      @ip.pick(view, x, y)
      return unless @ip.valid?
      unless @p1
        @p1 = @ip.position
        @ip1.copy!(@ip)
        help
        view.invalidate
        return
      end
      fit = fit_of(view, @p1, @ip.position)
      unless fit
        UI.beep
        help
        return
      end
      model = view.model
      model.start_operation('샤시 넣기', true)
      begin
        g = Core.build(model, fit, @flip)
        model.commit_operation
        @p1 = nil; @fit = nil; @msg = nil
      rescue StandardError => e
        model.abort_operation
        DabinSash.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
        @msg = e.message.to_s
        UI.beep
      end
      help
      view.invalidate
    end

    def getExtents
      bb = Geom::BoundingBox.new
      bb.add(@p1) if @p1
      bb.add(@ip.position) if @ip && @ip.valid?
      if @fit
        bb.add(@fit[:o].offset(@fit[:y], 400.0 * MM).offset(Geom::Vector3d.new(0, 0, 1), @fit[:h]))
      end
      bb
    end

    # 넣기 전 미리보기: 개구부 테두리, 비율대로 나눈 세로선, 벽 속으로 들어가는 깊이, 실내 쪽 표시 (샤시는 벽 면에서 집 안쪽으로 10 나온다)
    def draw(view)
      @ip.draw(view) if @ip && @ip.valid? && @ip.display?
      if @msg && !@fit && @p1 && @ip.valid?
        sc = view.screen_coords(@ip.position)
        begin
          view.draw_text(Geom::Point3d.new(sc.x + 18, sc.y + 18, 0), @msg, color: Sketchup::Color.new(200, 40, 30), size: 12, bold: true)
        rescue StandardError
          nil
        end
      end
      return unless @fit
      f = @fit
      up = Geom::Vector3d.new(0, 0, 1)
      at = lambda { |a, d, z| f[:o].offset(f[:x], a).offset(f[:y], d - INTO_ROOM * MM).offset(up, z) }
      front = [at.call(0, 0, 0), at.call(f[:w], 0, 0), at.call(f[:w], 0, f[:h]), at.call(0, 0, f[:h])]
      blue = Sketchup::Color.new(30, 90, 200)
      view.line_stipple = ''
      view.drawing_color = Sketchup::Color.new(120, 190, 230, 70)
      view.draw(GL_QUADS, front)
      view.line_width = 3
      view.drawing_color = blue
      view.draw(GL_LINE_LOOP, front)
      spec, why = DabinSash.pick
      if spec && spec[2] > 1
        r = DabinSash.ratio
        sum = r.inject(:+); acc = 0.0
        ls = []
        r[0...-1].each do |v|
          acc += v
          ls << at.call(f[:w] * acc / sum, 0, 0) << at.call(f[:w] * acc / sum, 0, f[:h])
        end
        view.line_width = 2
        view.draw(GL_LINES, ls) unless ls.empty?
      end
      dep = 250.0 * MM
      back = [at.call(0, dep, 0), at.call(f[:w], dep, 0), at.call(f[:w], dep, f[:h]), at.call(0, dep, f[:h])]
      view.line_width = 1
      view.line_stipple = '-'
      view.draw(GL_LINE_LOOP, back)
      view.draw(GL_LINES, front.zip(back).flatten)
      view.line_stipple = ''
      txt = lambda do |pt, s, col|
        sc = view.screen_coords(pt)
        begin
          view.draw_text(Geom::Point3d.new(sc.x - 20, sc.y - 8, 0), s, color: col, size: 13, bold: true)
        rescue StandardError
          view.draw_text(Geom::Point3d.new(sc.x - 20, sc.y - 8, 0), s)
        end
      end
      txt.call(at.call(f[:w] / 2, 0, f[:h] / 2), @flip ? '실외 쪽 (뒤집음)' : '실내 쪽', blue)
      sc = view.screen_coords(front[3])
      label = why || "샤시 #{DabinSash.kind} #{spec[2] > 1 ? DabinSash.ratio_text : ''} · #{(f[:w] / MM).round}×#{(f[:h] / MM).round}"
      view.draw_text(Geom::Point3d.new(sc.x + 10, sc.y - 22, 0), label)
    rescue StandardError => e
      DabinSash.log("미리보기 오류: #{e.class}: #{e.message}")
    end
  end

  module Panel
    def self.back
      Sketchup.focus if Sketchup.respond_to?(:focus)
    rescue StandardError
      nil
    end

    def self.close
      d = @dlg
      @dlg = nil
      d.close if d && d.visible?
    rescue StandardError
      nil
    end

    def self.release(tool)
      @tool = nil if @tool.equal?(tool)
    end

    def self.show(tool = nil)
      @tool = tool
      if @dlg && @dlg.visible?        # 이미 떠 있으면 그대로 쓴다
        @dlg.bring_to_front
        return
      end
      close
      @dlg = UI::HtmlDialog.new(dialog_title: '샤시 넣기', preferences_key: 'DabinSash2', width: 340, height: 640, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
      dlg = @dlg
      dlg.add_action_callback('change') do |_ctx, json|
        v = begin
          JSON.parse(json.to_s)
        rescue StandardError
          {}
        end
        Sketchup.write_default(DICT, 'kind', v['kind'].to_s) if KINDS.key?(v['kind'].to_s)
        Sketchup.write_default(DICT, 'ratio', v['ratio'].to_s) if DabinSash.parse(v['ratio'])
        spec, why = DabinSash.pick
        img = spec ? Core.thumb(Sketchup.active_model, spec) : nil
        dlg.execute_script("note(#{(why || '').to_json}, #{(spec ? spec[0] : '').to_json}, #{(img || '').to_json})")
        Sketchup.active_model.active_view.invalidate
        # 스페이스로 도구에서 나간 뒤에 창에서 종류·비율을 고르면, 다시 넣기 도구를 켠다 (창은 그대로 둔다)
        DabinSash.start if v['back'] && @tool.nil?
        back if v['back']
      end
      dlg.set_on_closed do
        if @dlg == dlg
          @dlg = nil
          t = @tool
          @tool = nil
          t.closed if t
        end
      end
      dlg.set_html(html)
      dlg.show
    end

    def self.html
      k = DabinSash.kind
      opts = KINDS.keys.map { |n| "<option#{n == k ? ' selected' : ''}>#{n}</option>" }.join
      one = KINDS.select { |_n, h| h.key?(1) }.keys
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
body{font-family:'Malgun Gothic',sans-serif;font-size:13px;margin:0;background:#f3f5f8;color:#222;user-select:none}
.head{padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.box{margin:10px;padding:10px 12px;background:#fff;border:1px solid #dde2ea;border-radius:8px}
.line{display:flex;align-items:center;gap:8px;margin-bottom:10px}.line:last-child{margin-bottom:0}.line b{min-width:56px}
select,input{padding:5px 6px;font-size:14px;border:1px solid #c3cad6;border-radius:6px;font-family:inherit}
input{width:90px;text-align:center}select{min-width:120px}
.q{display:flex;gap:6px;flex-wrap:wrap}.q button{font-family:inherit;font-size:13px;padding:5px 10px;border:1px solid #c3cad6;border-radius:14px;background:#fff;cursor:pointer}
.q button.on{background:#1f64d6;color:#fff;border-color:#1f64d6;font-weight:bold}
.pv{text-align:center}#dia{display:block;width:100%;height:150px}#ph{max-width:100%;max-height:170px;display:none;margin:6px auto 0}#pn{font-size:12px;color:#444;margin-top:4px}
.tip{color:#6a7482;font-size:12px;line-height:1.6}#why{color:#c0392b;font-weight:bold}
</style></head><body>
<div class="head">샤시 넣기</div>
<div class="box">
  <div class="line"><b>종류</b><select id="kind">#{opts}</select></div>
  <div class="line" id="rrow"><b>비율</b><input id="ratio" value="#{DabinSash.ratio_text}"></div>
  <div class="line" id="qrow"><b></b><div class="q" id="q"></div></div>
</div>
<div class="box pv"><svg id="dia" viewBox="0 0 300 150"></svg><img id="ph"><div id="pn"></div></div>
<div class="box tip"><span id="why"></span>개구부의 <b>한 꼭짓점</b>을 클릭하고 <b>대각선 꼭짓점</b>을 클릭하면 그 크기에 맞춰 생깁니다. 샤시는 클릭한 벽 면에서 집 안쪽으로 10 나옵니다. 비율의 숫자 개수가 짝 수입니다 (1:1 은 2짝, 1:2:1 은 3짝). Tab 은 실내·실외 뒤집기, 스페이스는 끄기.</div>
<script>
function el(i){return document.getElementById(i);}
var ONE=#{one.to_json},QS=['1:1','1:2','2:1','1:2:1','1:1:1'];
function send(b){sketchup.change(JSON.stringify({kind:el('kind').value,ratio:el('ratio').value,back:!!b}));show();}
function show(){dia();var o=ONE.indexOf(el('kind').value)>=0;el('rrow').style.display=o?'none':'flex';el('qrow').style.display=o?'none':'flex';
  var h='';for(var i=0;i<QS.length;i++)h+='<button class="'+(QS[i]==el('ratio').value?'on':'')+'" onclick="pick(\\''+QS[i]+'\\')">'+QS[i]+'</button>';el('q').innerHTML=h;}
function pick(r){el('ratio').value=r;if(document.activeElement)document.activeElement.blur();send(true);}
function note(w,n,img){el('why').textContent=w?w+' ':'';el('pn').textContent=n?('쓰는 소스: '+n):'';
  if(img){el('ph').src='data:image/png;base64,'+img;el('ph').style.display='block';}else{el('ph').style.display='none';}}
// 비율대로 나눈 앞모습 그림 (창짝이 어떻게 나뉘는지)
function dia(){var one=ONE.indexOf(el('kind').value)>=0,r=one?[1]:el('ratio').value.split(/[^0-9.]+/).filter(function(x){return x!=='';}).map(parseFloat);
  var ok=r.length>0&&r.every(function(v){return v>0;});if(!ok)r=[1];
  var sum=r.reduce(function(a,b){return a+b;},0),tall=el('kind').value=='분합창'||el('kind').value=='루버창';
  var W=tall?190:250,H=tall?130:105,x0=(300-W)/2,y0=(150-H)/2-6,o='';
  o+='<rect x="'+x0+'" y="'+y0+'" width="'+W+'" height="'+H+'" fill="#3a4654"/>';
  var acc=0,f=5;
  for(var i=0;i<r.length;i++){var a=x0+f+(W-2*f)*acc/sum;acc+=r[i];var b=x0+f+(W-2*f)*acc/sum;
    o+='<rect x="'+(a+2)+'" y="'+(y0+f+2)+'" width="'+(b-a-4)+'" height="'+(H-2*f-4)+'" fill="#cfe6ee" stroke="#f4f6f8" stroke-width="3"/>';
    o+='<text x="'+((a+b)/2)+'" y="'+(y0+H/2+5)+'" font-size="15" font-weight="bold" fill="#1f64d6" text-anchor="middle">'+(one?'':r[i])+'</text>';}
  o+='<text x="150" y="146" font-size="12" fill="#555" text-anchor="middle">'+el('kind').value+(one?'':' '+r.join(':')+' ('+r.length+'짝)')+'</text>';
  el('dia').innerHTML=o;}
el('kind').onchange=function(){el('kind').blur();send(true);};
el('ratio').onchange=function(){send(false);};
el('ratio').onkeydown=function(e){if(e.keyCode==13){el('ratio').blur();send(true);}};
show();send(false);
</script></body></html>
      HTML
    end
  end

  def self.start
    unless File.exist?(SRC0)
      UI.messagebox("샤시 소스 파일이 없습니다.\n#{SRC0}")
      return
    end
    Sketchup.active_model.select_tool(Tool.new)
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    cmd = UI::Command.new('샤시 넣기') { DabinSash.start }
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '샤시 넣기'
    cmd.status_bar_text = '샤시 종류와 비율을 정하고, 개구부의 한 꼭짓점과 대각선 꼭짓점을 클릭하면 그 크기에 맞춘 샤시가 생깁니다.'
    UI.menu('Extensions').add_item(cmd)
    tb = UI::Toolbar.new('샤시 넣기')
    tb.add_item(cmd)
    tb.get_last_state == TB_NEVER_SHOWN ? tb.show : tb.restore
  end
end

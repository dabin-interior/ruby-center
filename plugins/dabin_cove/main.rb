# encoding: UTF-8
# 다빈 간접등 (DabinCove)
#   시작점과 끝점을 클릭하면 그 선에서부터 빛이 번지는 모습을 만든다. 등기구는 그리지 않는다.
#   선 쪽이 밝고 멀어질수록 서서히 사라지는 무늬(투명 그라데이션 그림)를 면 한 장에 입힌다. 테두리 선은 숨긴다.
require 'sketchup.rb'

module DabinCove
  DICT = 'DabinCove' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)
  TAG = '간접등' unless defined?(TAG)
  unless defined?(COLORS3)
    COLORS3 = true
    remove_const(:COLORS) if const_defined?(:COLORS)
    remove_const(:TEX) if const_defined?(:TEX)
    # 흰 벽 위에서도 보이도록 실제 빛보다 진하게 잡은 색
    COLORS = { '전구색' => [255, 186, 84], '주백색' => [255, 218, 140], '주광색' => [176, 216, 255] }.freeze
    TEX = { '전구색' => 'tex3_warm.png', '주백색' => 'tex3_neutral.png', '주광색' => 'tex3_cool.png' }.freeze
  end

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  def self.color_name
    v = Sketchup.read_default(DICT, 'color', '전구색').to_s
    COLORS.key?(v) ? v : '전구색'
  end

  # 빛이 번지는 길이 (mm)
  def self.reach
    v = Sketchup.read_default(DICT, 'reach', 450.0).to_f
    v >= 50.0 && v <= 3000.0 ? v : 450.0
  end

  def self.ask
    r = UI.inputbox(['빛 색', '빛이 번지는 길이 (mm)'], [color_name, reach], [COLORS.keys.join('|'), ''], '간접등')
    return false unless r
    Sketchup.write_default(DICT, 'color', r[0].to_s) if COLORS.key?(r[0].to_s)
    v = r[1].to_f
    Sketchup.write_default(DICT, 'reach', v) if v >= 50.0 && v <= 3000.0
    true
  end

  # 광선. 도면 그림(Image)과 이미 넣은 간접등은 없는 것처럼 지나간다. [닿은 점, 경로, 거리]
  def self.ray(model, org, dir)
    o = org
    20.times do
      r = model.raytest([o, dir])
      return nil unless r
      path = r[1] || []
      bad = path.any? { |e| e.is_a?(Sketchup::Image) || (e.respond_to?(:get_attribute) && (e.get_attribute(DICT, 'cove') || e.get_attribute(DICT, 'glow'))) }          # 켜 둔 다운라이트 빛 기둥도 없는 것처럼 지나간다
      return [r[0], path, r[0].distance(org).to_f] unless bad
      o = r[0].offset(dir, 0.5 * MM)
    end
    nil
  end

  def self.path_tr(path)
    tr = Geom::Transformation.new
    (path || [])[0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
    tr
  end

  def self.unit(v)
    return nil if v.length.to_f < 1.0e-9
    w = v.clone
    w.normalize!
    w
  end

  def self.dotv(a, b)
    a.x.to_f * b.x.to_f + a.y.to_f * b.y.to_f + a.z.to_f * b.z.to_f
  end

  def self.move(pt, *terms)
    x = pt.x.to_f; y = pt.y.to_f; z = pt.z.to_f
    terms.each_slice(2) do |v, k|
      x += v.x.to_f * k; y += v.y.to_f * k; z += v.z.to_f * k
    end
    Geom::Point3d.new(x, y, z)
  end

  def self.world_normal(face, tr, against)
    n = unit(face.normal.transform(tr))
    return nil unless n
    n.reverse! if dotv(n, against) > 0
    n
  end


  # ---------------------------------------------------------------
  # 어디에 어떻게 놓을지 계산 (미리보기와 만들기가 같이 쓴다)
  #   a, b  : 클릭한 두 점 (간접등이 지나가는 선)
  #   face  : 첫 점을 찍은 면
  #   turn  : Tab 을 누른 횟수 (누를 때마다 빛이 번지는 방향이 선을 축으로 30도씩 돈다)
  # ---------------------------------------------------------------
  module Plan
    GAP = 1.5         # 빛 면을 벽·바닥에서 띄우는 간격 (mm)

    def self.find(view, a, b, face, ftr, turn, face2 = nil, ftr2 = nil)
      model = view.model
      eye = view.camera.eye
      return nil if a.distance(b).to_f < 20.0 * MM
      mid0 = Geom.linear_combination(0.5, a, 0.5, b)
      line = DabinCove.unit(b - a)
      # 빛이 놓일 면의 방향. 찍은 면이 선과 나란해야 쓸 수 있다.
      # (모서리를 찍으면 선을 가로막고 선 옆벽이 잡히기도 한다. 그러면 끝점 쪽 면을 보고, 그것도 아니면 선에 맞춰 직접 정한다)
      nf = nil
      [[face, ftr], [face2, ftr2]].each do |fc, tr|
        next unless fc && fc.valid? && tr
        cand = DabinCove.world_normal(fc, tr, mid0 - eye)
        next unless cand && DabinCove.dotv(cand, line).abs < 0.2
        nf = cand
        break
      end
      unless nf
        if line.z.to_f.abs < 0.7
          # 누운 선: 선을 품은 세로 면(벽)으로 본다. 빛은 아래로
          nf = DabinCove.unit(Geom::Vector3d.new(-line.y.to_f, line.x.to_f, 0.0))
        else
          # 선 선: 보는 쪽을 향한 세로 면
          ev = eye - mid0
          nf = DabinCove.unit(Geom::Vector3d.new(ev.x.to_f, ev.y.to_f, 0.0)) || Geom::Vector3d.new(1, 0, 0)
        end
        nf.reverse! if DabinCove.dotv(nf, mid0 - eye) > 0
      end
      # 둘째 점을 첫 점의 면 위로 내린다
      b = DabinCove.move(b, nf, -DabinCove.dotv(b - a, nf))
      return nil if a.distance(b).to_f < 20.0 * MM
      u = DabinCove.unit(b - a)
      p = DabinCove.unit(u * nf)
      return nil unless p
      mid = Geom.linear_combination(0.5, a, 0.5, b)
      cands = []
      [1.0, -1.0].each do |sg|
        d = Geom::Vector3d.new(p.x * sg, p.y * sg, p.z * sg)
        cands << { pt: a, nrm: nf, dir: d, kind: :self }
      end
      # 선 바로 옆에 선 다른 면(벽)이 있으면, 그 면을 타고 번지는 것도 후보
      [1.0, -1.0].each do |sg|
        d = Geom::Vector3d.new(p.x * sg, p.y * sg, p.z * sg)
        rw = DabinCove.ray(model, DabinCove.move(mid, nf, 5.0 * MM), d)
        next unless rw && rw[2] <= 80.0 * MM && rw[1].last.is_a?(Sketchup::Face)
        nw = DabinCove.world_normal(rw[1].last, DabinCove.path_tr(rw[1]), d)
        next unless nw && DabinCove.dotv(nw, d).abs > 0.7
        k = DabinCove.dotv(nf, nw)
        dn = DabinCove.unit(nf - Geom::Vector3d.new(nw.x * k, nw.y * k, nw.z * k))
        next unless dn
        cands << { pt: rw[0], nrm: nw, dir: dn, kind: :wall, d: rw[2] }
      end
      # 처음 고를 후보: 선 면(벽)이면 아래로, 누운 면이면 옆 벽을 타고(없으면 보는 쪽으로)
      first = if nf.z.to_f.abs < 0.3
                cands.select { |c| c[:kind] == :self }.min_by { |c| c[:dir].z.to_f }
              else
                cands.select { |c| c[:kind] == :wall }.min_by { |c| c[:d] } ||
                  cands.select { |c| c[:kind] == :self }.max_by { |c| DabinCove.dotv(c[:dir], eye - mid) }
              end
      c = first
      # 선을 면 위에 올린 자리
      flat = lambda do |q|
        k = DabinCove.dotv(q - c[:pt], c[:nrm])
        DabinCove.move(q, c[:nrm], -k)
      end
      a0 = flat.call(a); b0 = flat.call(b)
      # Tab 을 누를 때마다 선을 축으로 30도씩 돌린다 (0 = 처음 방향, 6번 = 반대쪽)
      deg = (turn % 12) * 30
      dir = c[:dir]
      dir = dir.transform(Geom::Transformation.rotation(a0, u, deg * Math::PI / 180.0)) if deg != 0
      dir = DabinCove.unit(dir)
      nrm = DabinCove.unit(u * dir)
      m1 = Geom.linear_combination(0.5, a0, 0.5, b0)
      nrm.reverse! if DabinCove.dotv(nrm, eye - m1) < 0
      a0 = DabinCove.move(a0, nrm, GAP * MM); b0 = DabinCove.move(b0, nrm, GAP * MM)
      m1 = DabinCove.move(m1, nrm, GAP * MM)
      len = DabinCove.reach * MM
      rc = DabinCove.ray(model, DabinCove.move(m1, nrm, 3.0 * MM, dir, 2.0 * MM), dir)
      # 가다가 상판·바닥에 닿으면 거기서 멈춘다. 다만 바로 코앞(40 안쪽)에서 막히면 벽 속을 향해 돌린 것이므로
      # 자르지 않고 그대로 보여 준다 (돌아가는 모습이 사라지지 않게)
      len = rc[2] + 1.0 * MM if rc && rc[2] > 40.0 * MM && rc[2] + 1.0 * MM < len
      fwd, bk = DabinCove::Builder.split(model, m1, nrm, dir, len)
      { quad: [DabinCove.move(a0, dir, -bk), DabinCove.move(b0, dir, -bk), DabinCove.move(b0, dir, fwd), DabinCove.move(a0, dir, fwd)],
        line: [a0, b0], fwd: fwd, back: bk,
        len: a0.distance(b0).to_f, spread: len, deg: deg, mid: m1, u: u, nrm: nrm, base: DabinCove.unit(c[:dir]), dir: dir,
        note: "방향 #{deg}도 · 번짐 #{(len * 25.4).round}" }
    rescue StandardError => e
      DabinCove.log("찾기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
      nil
    end
  end

  # ---------------------------------------------------------------
  # 만들기: 선 쪽이 밝고 멀어질수록 서서히 사라지는 무늬를 입힌 면 한 장. 테두리 선은 숨긴다
  # ---------------------------------------------------------------
  module Builder
    def self.mat(model, cname)
      name = "다빈_간접등빛3_#{cname}"
      m = model.materials[name]
      return m if m && m.texture
      m ||= model.materials.add(name)
      path = File.join(File.dirname(__FILE__), DabinCove::TEX[cname])
      raise '빛 무늬 파일이 없습니다.' unless File.exist?(path)
      m.texture = path
      m
    end

    # 번지는 빛 무늬 (선 쪽이 밝게 맺히고 길게 옅어지며, 양 끝은 옆으로도 사라진다)
    TEX4 = { '전구색' => 'tex4_warm.png', '주백색' => 'tex4_neutral.png', '주광색' => 'tex4_cool.png' }.freeze unless defined?(TEX4)

    # 우물천장 선을 따라 도는 빛 무늬 (선이 또렷하지 않고 넓고 부드럽게 퍼진다)
    TEX5 = { '전구색' => 'tex5_warm.png', '주백색' => 'tex5_neutral.png', '주광색' => 'tex5_cool.png' }.freeze unless defined?(TEX5)

    def self.mat5(model, cname)
      name = "다빈_간접등빛5_#{cname}"
      m = model.materials[name] || model.materials.add(name)
      path = File.join(File.dirname(__FILE__), TEX5[cname])
      raise '빛 무늬 파일이 없습니다.' unless File.exist?(path)
      m.texture = path unless m.texture && File.basename(m.texture.filename.to_s) == TEX5[cname]
      m
    end

    def self.mat4(model, cname)
      name = "다빈_간접등빛4_#{cname}"
      m = model.materials[name] || model.materials.add(name)
      path = File.join(File.dirname(__FILE__), TEX4[cname])
      raise '빛 무늬 파일이 없습니다.' unless File.exist?(path)
      m.texture = path unless m.texture && File.basename(m.texture.filename.to_s) == TEX4[cname]
      m
    end

    # 선 a→b 에서 dir 쪽으로 len 만큼 번지는 빛 띠. 끝이 벽에 막히지 않은 쪽은 옆으로도 서서히 사라진다
    #   v0 : 무늬를 어디서부터 쓸지 (0.02 = 가장 밝은 데서부터 · 클수록 옅게 시작)
    def self.band(ents, inv, m, a, b, dir, len, v0, open_a, open_b)
      l = a.distance(b).to_f
      u = DabinCove.unit(b - a)
      cw = [len * 0.4, l / 3.0].min
      p1 = DabinCove.move(a, u, cw); p2 = DabinCove.move(b, u, -cw)
      n = 0
      [[a, p1, (open_a ? [0.01, 0.16] : [0.3, 0.4])], [p1, p2, [0.4, 0.6]], [p2, b, (open_b ? [0.84, 0.99] : [0.6, 0.7])]].each do |s, e, uu|
        pts = [s, e, DabinCove.move(e, dir, len), DabinCove.move(s, dir, len)].map { |q| q.transform(inv) }
        f = ents.add_face(pts)
        next unless f
        uv = [[uu[0], v0], [uu[1], v0], [uu[1], 0.975], [uu[0], 0.975]].map { |x, y| Geom::Point3d.new(x, y, 0) }
        map = []
        pts.each_with_index { |q, i| map << q << uv[i] }
        [true, false].each do |front|
          begin
            f.position_material(m, map, front)
          rescue StandardError
            f.position_material(m, map.first(6), front)
          end
        end
        n += 1
      end
      n
    end

    # 간접등은 원래처럼 선에서 한쪽(비추는 쪽)으로만 번진다 → [앞, 뒤]
    def self.split(_model, _m1, _nrm, _dir, len)
      [len, 0.0]
    end

    # 원래 모양: 선 쪽이 밝고 멀어질수록 사라지는 무늬를 입힌 면 한 장
    def self.plain(model, ents, inv, cname, a, b, dir, len)
      m = mat(model, cname)
      pts = [a, b, DabinCove.move(b, dir, len), DabinCove.move(a, dir, len)].map { |q| q.transform(inv) }
      f = ents.add_face(pts)
      raise '빛 면을 만들지 못했습니다.' unless f
      # 무늬 자리: 선 쪽 = 무늬 아래(밝음), 먼 쪽 = 무늬 위(투명). 가장자리 번짐을 피해 살짝 안쪽만 쓴다
      uv = [[0.2, 0.02], [0.8, 0.02], [0.8, 0.975], [0.2, 0.975]].map { |x, y| Geom::Point3d.new(x, y, 0) }
      map = []
      pts.each_with_index { |q, i| map << q << uv[i] }
      [true, false].each do |front|
        begin
          f.position_material(m, map, front)
        rescue StandardError
          f.position_material(m, map.first(6), front)
        end
      end
      f
    end

    # 선 a0→b0 을 따라 번지는 빛을 ents 에 넣는다: 선이 가장 밝고 앞(fwd) · 뒤(back)로 서서히 사라지는 납작한 빛 한 겹 (꺾인 ㄴ자 면은 만들지 않는다)
    #   새로 넣을 때와 예전 것을 새 모양으로 바꿀 때 같이 쓴다 → [a 끝 열림?, b 끝 열림?]
    def self.fill(model, ents, inv, m, a0, b0, dir, u, nrm, fwd, back)
      # 선의 끝이 벽에 닿아 있으면 그쪽은 끊지 않는다 (구석까지 빛이 찬다). 허공에서 끝나면 옆으로 사라지게 한다
      shut = lambda do |q, way|
        r = DabinCove.ray(model, DabinCove.move(q, nrm, 5.0 * MM, dir, 10.0 * MM, way, -5.0 * MM), way)
        r && r[2] <= 80.0 * MM
      end
      open_a = !shut.call(a0, u.reverse); open_b = !shut.call(b0, u)
      n = band(ents, inv, m, a0, b0, dir, fwd, 0.02, open_a, open_b)
      raise '빛 면을 만들지 못했습니다.' if n.zero?
      band(ents, inv, m, a0, b0, dir.reverse, back, 0.02, open_a, open_b) if back > 5.0 * MM
      [open_a, open_b]
    end

    # 간접등 빛 (우물천장 빛과 같은 모습): 선 둘레로 부드럽게 번지고, 비추는 쪽(dir)으로 len 만큼 내려온다
    #   · 비추는 쪽: 선에서 dir 로 번지는 빛
    #   · 선 둘레: 선에 맞닿은 면(천장 · 장 밑면 등)을 따라 양옆으로 번지는 빛 (맞닿은 면이 없으면 선 높이에서 양옆으로)
    #   선이 허공에서 끝나면 그 끝은 옆으로도 사라지고, 벽에 닿아 끝나면 구석까지 찬다
    def self.glow(model, ents, inv, cname, a0, b0, dir, u, nrm, len)
      m = mat5(model, cname)
      shut = lambda do |q, way|
        r = DabinCove.ray(model, DabinCove.move(q, nrm, 5.0 * MM, dir, 10.0 * MM, way, -5.0 * MM), way)
        r && r[2] <= 80.0 * MM
      end
      open_a = !shut.call(a0, u.reverse); open_b = !shut.call(b0, u)
      n = band(ents, inv, m, a0, b0, dir, len, 0.02, open_a, open_b)
      raise '빛 면을 만들지 못했습니다.' if n.zero?
      m1 = Geom.linear_combination(0.5, a0, 0.5, b0)
      rb = DabinCove.ray(model, DabinCove.move(m1, nrm, 60.0 * MM, dir, 20.0 * MM), dir.reverse)
      back = rb && rb[2] <= 50.0 * MM ? rb[2] - 20.0 * MM - 1.5 * MM : 0.0       # 선 바로 뒤에 맞닿은 면까지
      a2 = DabinCove.move(a0, dir, -back); b2 = DabinCove.move(b0, dir, -back)
      wd = Upgrade.halo * MM
      band(ents, inv, m, a2, b2, nrm, wd, 0.02, open_a, open_b)
      band(ents, inv, m, a2, b2, nrm.reverse, wd, 0.02, open_a, open_b)
      n
    end

    def self.build(model, plan)
      cname = DabinCove.color_name
      inv = model.edit_transform.inverse
      g = model.active_entities.add_group
      glow(model, g.entities, inv, cname, plan[:line][0], plan[:line][1], plan[:dir], plan[:u], plan[:nrm], plan[:spread])
      g.entities.grep(Sketchup::Edge).each { |ed| ed.hidden = true }
      g.casts_shadows = false
      g.receives_shadows = false
      g.name = "간접등 #{cname} #{(plan[:len] * 25.4).round}"
      g.set_attribute(DICT, 'cove', true)
      g.set_attribute(DICT, 'len', plan[:len] * 25.4)
      g.set_attribute(DICT, 'style', 7)                    # 선 둘레로 번지고 비추는 쪽으로 내려오는 빛
      g.layer = model.layers[TAG] || model.layers.add(TAG)
      # 간접등 태그가 꺼져 있으면 넣어도 안 보이므로 켠다
      shown = g.layer.visible?
      g.layer.visible = true unless shown
      DabinCove.log("만듦: 빛 면 #{g.entities.grep(Sketchup::Face).size}장 | 태그 #{shown ? '켜져 있었음' : '꺼져 있어서 켬'}")
      g
    end
  end

  # ---------------------------------------------------------------
  # 조명 켜기 버튼이 부른다. 넣어 둔 간접등의 빛 모양을 지금 방식으로 맞춘다 (자리 · 길이 · 이름 · 태그는 그대로, 빛 면만 다시 만든다).
  #   · 우물천장의 빛: 아래로 드리운 예전 빛 → 입구 테두리 선을 따라 양옆으로 번지는 빛
  #   · 간접등 루비로 넣은 것: 우물천장 빛과 같은 모습(선 둘레로 번지고 비추는 쪽으로 내려오는 빛)으로
  #   하나라도 실패하면 전부 그대로 둔다
  # ---------------------------------------------------------------
  module Upgrade
    def self.halo; 260.0; end                              # 우물천장 선에서 양옆으로 번지는 폭 (mm)
    def self.drop; 300.0; end                              # 우물천장 선에서 아래로 내려오는 길이 (mm)

    def self.olds(ents, tr, depth, out, seen)
      ents.each do |e|
        next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        if e.get_attribute(DICT, 'cove')
          st = e.get_attribute(DICT, 'style').to_i
          todo = e.get_attribute('DabinWell', 'well_glow') ? [0, 2, 5].include?(st) : st != 7
          next if !todo || seen[e.definition]
          seen[e.definition] = true
          out << [e, tr * e.transformation]
        elsif depth < 4
          olds(e.definition.entities, tr * e.transformation, depth + 1, out, seen)
        end
      end
      out
    end

    def self.run(model)
      lay = nil
      list = olds(model.entities, Geom::Transformation.new, 0, [], {})
      return 0 if list.empty?
      model.start_operation('간접등 빛 모양 맞추기', true)
      # 꺼 둔 태그(천장 등)의 면도 읽어야 자리를 제대로 잡는다 → 잠깐 모두 켰다가 끝나면 원래대로
      lay = model.layers.map { |l| [l, l.visible?] }
      lay.each { |l, v| l.visible = true unless v }
      n = 0
      wells = list.select { |g, _| g.get_attribute('DabinWell', 'well_glow') }
      n += well(model, wells) unless wells.empty?
      (list - wells).each { |g, tr| n += 1 if cove(model, g, tr) }
      lay.each { |l, v| l.visible = v if l.valid? && l.visible? != v }
      model.commit_operation
      DabinCove.log("간접등 #{n}개의 빛 모양을 맞춤 (찾은 것 #{list.size}개)")
      n
    rescue StandardError => e
      model.abort_operation
      (lay || []).each { |l, v| l.visible = v if l.valid? && l.visible? != v }          # 켜 둔 태그를 원래대로
      DabinCove.log("빛 모양 맞추기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      0
    end

    def self.paint(ents, pts, m, vs)
      uv = [[0.4, vs[0]], [0.6, vs[0]], [0.6, vs[1]], [0.4, vs[1]]].map { |x, y| Geom::Point3d.new(x, y, 0) }
      keep = (0...pts.size).select { |i| pts[i].distance(pts[(i + 1) % pts.size]) > 0.05 * MM }
      return if keep.size < 3
      pts = keep.map { |i| pts[i] }; uv = keep.map { |i| uv[i] }
      f = ents.add_face(pts)
      return unless f
      map = []
      pts.each_with_index { |x, i| map << x << uv[i] }
      [true, false].each do |front|
        begin
          f.position_material(m, map, front)
        rescue StandardError
          f.position_material(m, map.first(6), front)
        end
      end
    end

    def self.finish(g, style = 7)
      g.entities.grep(Sketchup::Edge).each { |ed| ed.hidden = true }
      g.set_attribute(DICT, 'style', style)
    end

    # 면의 꼭짓점마다 [자리(모델 기준), 무늬의 세로 자리(0 = 가장 밝은 선 쪽)]
    def self.rows(f, tr, tw)
      h = f.get_UVHelper(true, false, tw)
      f.outer_loop.vertices.map { |v| q = v.position; r = h.get_front_UVQ(q); [q.transform(tr), r.y / r.z] }
    end

    # 간접등 루비로 넣은 것 → 우물천장 빛과 같은 모습(선 둘레로 번지고 비추는 쪽으로 내려오는 빛)으로
    def self.cove(model, g, tr)
      tw = Sketchup.create_texture_writer
      near = []; far = []; first = nil
      g.entities.grep(Sketchup::Face).each do |f|
        rw = rows(f, tr, tw)
        next unless rw.any? { |_, v| v < 0.1 }                         # 선에서 시작하는 면만 본다 (옆으로 꺾여 묻은 면은 버린다)
        first ||= rw                                                   # 맨 먼저 만든 면이 원래 비추던 쪽이다
        rw.each { |q, v| near << q if v < 0.1; far << q if v > 0.9 }
      end
      return false if near.size < 2 || far.empty?
      a, b = near.combination(2).max_by { |x, y| x.distance(y).to_f }  # 선의 양 끝
      f0 = first.select { |_, v| v > 0.9 }.map(&:first)
      n0 = first.select { |_, v| v < 0.1 }.map(&:first)
      return false if f0.empty? || n0.empty?
      u = DabinCove.unit(b - a)
      d0 = f0[0] - n0.min_by { |q| q.distance(f0[0]).to_f }
      k = DabinCove.dotv(d0, u)
      dir = DabinCove.unit(Geom::Vector3d.new(d0.x - u.x * k, d0.y - u.y * k, d0.z - u.z * k))      # 선에 직각인 번지는 방향
      return false unless u && dir
      ss = far.map { |q| DabinCove.dotv(q - a, dir) }
      len = [ss.max, 0.0].max + [-ss.min, 0.0].max                    # 번지는 전체 길이 (양옆으로 나뉘어 있으면 두 쪽을 더한다)
      cname = COLORS.keys.find { |c| g.name.to_s.include?(c) } || DabinCove.color_name
      mid = Geom.linear_combination(0.5, a, 0.5, b)
      n0 = DabinCove.unit(u * dir)
      return false unless n0
      # 빛 면은 벽 · 천장에서 살짝 띄워 놓았다 → 바로 뒤에 면이 있는 쪽의 반대가 앞
      nrm = [n0, n0.reverse].find { |n| r = DabinCove.ray(model, DabinCove.move(mid, dir, 10.0 * MM), n.reverse); r && r[2] <= 5.0 * MM } || n0
      g.entities.clear!
      Builder.glow(model, g.entities, tr.inverse, cname, a, b, dir, u, nrm, len)
      finish(g)
      true
    end

    # 우물천장의 빛 → 입구 테두리 선을 따라 한 바퀴, 선이 가장 밝고 양옆(천장 쪽 · 입구 안쪽)으로 번지는 납작한 빛
    def self.well(model, list)
      up = Geom::Vector3d.new(0, 0, 1)
      tw = Sketchup.create_texture_writer
      segs = {}
      nrms = Hash.new { |hh, k| hh[k] = [] }
      key = lambda { |q| [(q.x.to_f / MM * 2).round, (q.y.to_f / MM * 2).round] }
      list.each do |g, tr|
        halo = g.get_attribute(DICT, 'style').to_i >= 2                # 이미 천장에 번지는 모양으로 한 번 바꾼 것
        rs = g.entities.grep(Sketchup::Face).map do |f|
          if halo
            rw = rows(f, tr, tw)
            zs = rw.map { |q, _| q.z.to_f }
            next :skip if zs.max - zs.min > 0.5 * MM                   # 턱 안쪽에 세운 면은 버린다
            ln = rw.select { |_, v| v < 0.1 }.map(&:first); fr = rw.select { |_, v| v > 0.9 }.map(&:first)
            next nil if ln.size != 2 || fr.empty?
            a, b = ln
            mid = Geom.linear_combination(0.5, a, 0.5, b)
            nh = DabinCove.unit(Geom::Vector3d.new(-(b.y - a.y), b.x - a.x, 0))
            next nil unless nh
            out = DabinCove.dotv(fr[0] - mid, nh) >= 0 ? nh : nh.reverse
            rc = DabinCove.ray(model, DabinCove.move(mid, out, 20.0 * MM), up)
            next :skip unless rc && rc[2] <= 5.0 * MM                  # 입구 안쪽으로 뻗은 면은 버린다 (천장에 붙은 면만 읽는다)
            { a: a, b: b, o: out, zc: a.z.to_f + 1.5 * MM }
          else
            w = f.outer_loop.vertices.map { |v| v.position.transform(tr) }
            next nil unless w.size == 4
            a, b = w.sort_by { |q| -q.z.to_f }.first(2)
            next nil if (a.z.to_f - b.z.to_f).abs > 0.5 * MM
            nh = DabinCove.unit(Geom::Vector3d.new(-(b.y - a.y), b.x - a.x, 0))
            next nil unless nh
            mid = Geom.linear_combination(0.5, a, 0.5, b)
            # 바깥쪽 = 선 바로 옆 위에 간접등이 놓이는 바닥(턱 위)이 있는 쪽
            out = [nh, nh.reverse].find { |n| r = DabinCove.ray(model, DabinCove.move(mid, n, 25.0 * MM, up, -1.0 * MM), up); r && r[2] <= 4.0 * MM }
            next nil unless out
            rd = DabinCove.ray(model, DabinCove.move(mid, out, 25.0 * MM, up, -1.0 * MM), up.reverse)
            lh = rd && rd[2] < 600.0 * MM ? rd[2] + 1.0 * MM : 30.0 * MM          # 턱 높이 (선 옆에서 아래로 쏴서 천장 면까지)
            { a: a, b: b, o: out, zc: a.z.to_f - lh }
          end
        end
        rs = rs.reject { |r| r == :skip }
        next if rs.empty? || rs.any?(&:nil?)                           # 읽지 못한 묶음은 손대지 않는다
        segs[g] = [tr, rs]
        rs.each { |r| nrms[key.call(r[:a])] << r[:o]; nrms[key.call(r[:b])] << r[:o] }
      end
      # 꼭짓점에서 번지는 방향: 양옆 두 변의 바깥 방향을 합쳐 모서리에서도 끊기지 않게
      miter = lambda do |q|
        ns = nrms[key.call(q)]
        n1 = ns[0]; n2 = ns.find { |n| DabinCove.dotv(n, n1) < 0.9999 }
        next n1 unless n2
        k = 1.0 + DabinCove.dotv(n1, n2)
        next n1 if k < 0.2
        Geom::Vector3d.new((n1.x + n2.x) / k, (n1.y + n2.y) / k, 0)
      end
      # 둥근 모서리: 안쪽으로는 모서리 반지름보다 넓게 번질 수 없다 (면이 뒤집힌다)
      win = halo * MM
      segs.each_value do |_, rs|
        rs.each do |r|
          ns = nrms[key.call(r[:b])]
          n2 = ns.find { |n| DabinCove.dotv(n, r[:o]) < 0.9999 }
          next unless n2
          th = Math.acos([[DabinCove.dotv(r[:o], n2), -1.0].max, 1.0].min)
          next if th > 0.5 || th < 0.01                                # 각진 모서리는 괜찮다
          rad = r[:a].distance(r[:b]).to_f / th
          win = [win, rad * 0.9].min
        end
      end
      done = 0
      segs.each do |g, (tr, rs)|
        cname = COLORS.keys.find { |c| g.name.to_s.include?(c) } || DabinCove.color_name
        m = Builder.mat5(model, cname)
        inv = tr.inverse
        g.entities.clear!
        rs.each do |r|
          z = r[:zc] - 1.5 * MM
          ma = miter.call(r[:a]); mb = miter.call(r[:b])
          at = lambda { |q, v, k| Geom::Point3d.new(q.x + v.x * k, q.y + v.y * k, z).transform(inv) }
          paint(g.entities, [at.call(r[:a], ma, 0), at.call(r[:b], mb, 0), at.call(r[:b], mb, halo * MM), at.call(r[:a], ma, halo * MM)], m, [0.02, 0.975])      # 천장 쪽
          paint(g.entities, [at.call(r[:a], ma, 0), at.call(r[:b], mb, 0), at.call(r[:b], mb, -win), at.call(r[:a], ma, -win)], m, [0.02, 0.975])                # 입구 안쪽
          dn = lambda { |q, zz| Geom::Point3d.new(q.x, q.y, zz).transform(inv) }
          paint(g.entities, [dn.call(r[:a], z), dn.call(r[:b], z), dn.call(r[:b], z - drop * MM), dn.call(r[:a], z - drop * MM)], m, [0.2, 0.975])      # 아래로 (옅게)
        end
        finish(g, 6)
        done += 1
      end
      done
    end
  end

  # ---------------------------------------------------------------
  # 도구: 시작점 클릭 → 끝점 클릭
  # ---------------------------------------------------------------
  class CoveTool
    @@cursor = nil unless defined?(@@cursor)

    def activate
      @ip = Sketchup::InputPoint.new
      @ip1 = Sketchup::InputPoint.new
      reset
      help
    end

    # 화살표 옆에 간접등 표시가 붙은 커서 (도구가 켜져 있다는 표시)
    def onSetCursor
      @@cursor ||= begin
        ic = File.join(File.dirname(__FILE__), 'cursor.png')
        File.exist?(ic) ? UI.create_cursor(ic, 1, 1) : nil
      end
      UI.set_cursor(@@cursor) if @@cursor
    end

    def reset
      @a = nil
      @face = nil
      @ftr = nil
      @plan = nil
      @turn = 0
    end

    def deactivate(view)
      view.invalidate
    end

    def resume(view)
      help
      view.invalidate
    end

    def help
      Sketchup.status_text = if @a
                               "간접등 (#{DabinCove.color_name}): 끝점을 클릭 | Shift = 축 고정 | Tab(또는 ←→) = 빛 방향 30도씩 돌리기 (지금 #{(@turn % 12) * 30}도) | 숫자 입력 = 번지는 길이 | Esc = 다시"
                             else
                               "간접등 (#{DabinCove.color_name}): 시작점을 클릭 (빛이 시작되는 선의 한쪽 끝)"
                             end
      Sketchup.vcb_label = '번지는 길이'
      Sketchup.vcb_value = "#{DabinCove.reach.round}mm"
    end

    def enableVCB?
      true
    end

    def onUserText(text, view)
      v = text.to_s.gsub(/[^0-9.]/, '').to_f
      if v >= 50.0 && v <= 3000.0
        Sketchup.write_default(DICT, 'reach', v)
        update(view)
        help
      else
        UI.beep
      end
    end

    # Tab 또는 오른쪽 화살표 = 30도 돌리기, 왼쪽 화살표 = 반대로 30도
    def onKeyDown(key, _repeat, _flags, view)
      # Shift = 지금 가고 있는 축(방향)을 붙잡아 둔다. 떼면 풀린다
      if key == CONSTRAIN_MODIFIER_KEY && @a && @ip.valid?
        view.lock_inference(@ip, @ip1)
        return true
      end
      step = if key == 9 || key == VK_RIGHT
               1
             elsif key == VK_LEFT
               -1
             end
      return unless step
      @turn = (@turn + step) % 12
      update(view)
      help
      view.refresh
      true
    end

    def onKeyUp(key, _repeat, _flags, view)
      view.lock_inference if key == CONSTRAIN_MODIFIER_KEY
    end

    def onCancel(_reason, view)
      view.lock_inference
      reset
      help
      view.invalidate
    end

    # 마우스 아래의 면과 그 면이 놓인 자리
    def face_under(view, x, y)
      if @ip.face
        [@ip.face, @ip.transformation]
      else
        pr = view.pickray(x, y)
        r = DabinCove.ray(view.model, pr[0], pr[1])
        r && r[1].last.is_a?(Sketchup::Face) ? [r[1].last, DabinCove.path_tr(r[1])] : nil
      end
    end

    def update(view)
      f2 = @ip.valid? && @ip.face ? [@ip.face, @ip.transformation] : [nil, nil]
      @plan = @a && @ip.valid? ? Plan.find(view, @a, @ip.position, @face, @ftr, @turn, f2[0], f2[1]) : nil
      view.invalidate
    end

    def onMouseMove(_flags, x, y, view)
      if @a
        @ip.pick(view, x, y, @ip1)
      else
        @ip.pick(view, x, y)
      end
      view.tooltip = @ip.tooltip
      update(view)
      view.tooltip = "길이 #{(@plan[:len] * 25.4).round} · #{@plan[:note]}" if @plan
    end

    def getExtents
      bb = Geom::BoundingBox.new
      bb.add(@a) if @a
      bb.add(@ip.position) if @ip && @ip.valid?
      @plan[:quad].each { |q| bb.add(q) } if @plan
      bb
    end

    def draw(view)
      @ip.draw(view) if @ip.valid? && @ip.display?
      return unless @a
      view.line_width = 3
      view.drawing_color = Sketchup::Color.new(255, 170, 0)
      view.draw(GL_LINES, [@a, @ip.position]) if @ip.valid?
      view.line_width = 1
      return unless @plan
      draw_dial(view)
      # 미리보기: 가는 띠 여러 장을 점점 옅게 그려 번지는 모습을 보여 준다
      rgb = DabinCove::COLORS[DabinCove.color_name]
      q = @plan[:quad]
      n = 60
      n.times do |i|
        t0 = i.to_f / n; t1 = (i + 1).to_f / n
        tm = (t0 + t1) / 2.0
        tl = @plan[:back].to_f / (@plan[:back].to_f + @plan[:fwd].to_f)          # 선이 놓인 자리 (가장 밝다)
        dd = tm < tl ? (tl - tm) / tl : (tm - tl) / (1.0 - tl)
        al = 0.92 * (1.0 - dd)**1.8
        view.drawing_color = Sketchup::Color.new(rgb[0], rgb[1], rgb[2], (al * 255).round)
        view.draw(GL_QUADS, [Geom.linear_combination(1 - t0, q[0], t0, q[3]), Geom.linear_combination(1 - t0, q[1], t0, q[2]),
                             Geom.linear_combination(1 - t1, q[1], t1, q[2]), Geom.linear_combination(1 - t1, q[0], t1, q[3])])
      end
    end

    # 각도판: 선 가운데에 30도 눈금 12개가 달린 원을 그리고, 지금 방향을 굵은 바늘과 숫자로 보여 준다
    def draw_dial(view)
      c = @plan[:mid]; u = @plan[:u]; base = @plan[:base]
      r = view.pixels_to_model(70, c).to_f
      return if r <= 0.0
      at = lambda do |deg, k|
        d = deg.zero? ? base : base.transform(Geom::Transformation.rotation(c, u, deg * Math::PI / 180.0))
        DabinCove.move(c, d, r * k)
      end
      view.line_stipple = ''
      view.line_width = 1
      view.drawing_color = Sketchup::Color.new(90, 90, 90)
      view.draw(GL_LINE_LOOP, (0...72).map { |i| at.call(i * 5, 1.0) })
      ticks = []
      12.times { |i| ticks << at.call(i * 30, 0.82) << at.call(i * 30, 1.0) }
      view.line_width = 2
      view.draw(GL_LINES, ticks)
      view.line_width = 4
      view.drawing_color = Sketchup::Color.new(230, 60, 40)
      view.draw(GL_LINES, [c, at.call(@plan[:deg], 1.15)])
      view.line_width = 1
      sp = view.screen_coords(at.call(@plan[:deg], 1.35))
      begin
        view.draw_text(sp, "#{@plan[:deg]}도", color: Sketchup::Color.new(200, 40, 20), size: 13, bold: true)
      rescue StandardError
        view.draw_text(sp, "#{@plan[:deg]}도")
      end
    rescue StandardError
      nil
    end

    def onLButtonDown(_flags, x, y, view)
      @a ? @ip.pick(view, x, y, @ip1) : @ip.pick(view, x, y)
      unless @ip.valid?
        UI.beep
        return
      end
      unless @a
        fu = face_under(view, x, y)
        @face, @ftr = fu || [nil, nil]
        @a = @ip.position
        @ip1.copy!(@ip)
        @turn = 0
        help
        view.invalidate
        return
      end
      f2 = @ip.face ? [@ip.face, @ip.transformation] : [nil, nil]
      plan = Plan.find(view, @a, @ip.position, @face, @ftr, @turn, f2[0], f2[1])
      unless plan
        UI.beep
        Sketchup.status_text = '두 점이 너무 가깝거나 면을 찾지 못했습니다. 끝점을 다시 클릭해 주세요.'
        return
      end
      model = view.model
      model.start_operation('간접등 넣기', true)
      begin
        Builder.build(model, plan)
        model.commit_operation
        DabinCove.log("넣기: #{DabinCove.color_name} 길이 #{(plan[:len] * 25.4).round} | #{plan[:note]}")
      rescue StandardError => e
        model.abort_operation
        DabinCove.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
        UI.messagebox("간접등을 넣지 못했습니다.\n#{e.class}: #{e.message}")
      end
      view.lock_inference
      reset
      help
      view.invalidate
    end
  end

  def self.start
    return unless ask
    Sketchup.active_model.select_tool(CoveTool.new)
  rescue StandardError => e
    log("시작 오류: #{e.class}: #{e.message}")
    UI.messagebox("간접등 도구를 열지 못했습니다.\n#{e.message}")
  end

  def self.visible?
    l = Sketchup.active_model.layers[TAG]
    l.nil? || l.visible?
  end

  # 간접등 켜기/끄기 ('간접등' 태그를 보였다 숨겼다 한다)
  def self.toggle
    model = Sketchup.active_model
    l = model.layers[TAG]
    unless l
      UI.messagebox('아직 넣은 간접등이 없습니다.')
      return
    end
    model.start_operation('간접등 켜기/끄기', true)
    l.visible = !l.visible?
    model.commit_operation
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    dir = File.dirname(__FILE__)
    menu = UI.menu('Extensions').add_submenu('간접등')
    tb = UI::Toolbar.new('간접등')
    cmd = UI::Command.new('간접등 넣기') { DabinCove.start }
    icon = File.join(dir, 'icon_cove.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '간접등 넣기'
    cmd.status_bar_text = '시작점과 끝점을 클릭하면 그 선에서부터 빛이 번지는 간접등이 생깁니다.'
    menu.add_item(cmd)
    tb.add_item(cmd)
    eye = UI::Command.new('간접등 켜기/끄기') { DabinCove.toggle }
    on_icon = File.join(dir, 'icon_eye.png'); off_icon = File.join(dir, 'icon_eye_off.png')
    if File.exist?(on_icon)
      eye.small_icon = on_icon
      eye.large_icon = on_icon
    end
    eye.tooltip = '간접등 켜기/끄기'
    eye.status_bar_text = '넣어 둔 간접등을 한 번에 보였다 숨겼다 합니다.'
    shown = nil
    eye.set_validation_proc do
      now = DabinCove.visible?
      if now != shown && File.exist?(on_icon) && File.exist?(off_icon)
        shown = now
        pick = now ? on_icon : off_icon
        eye.small_icon = pick
        eye.large_icon = pick
      end
      MF_ENABLED
    end
    menu.add_item(eye)
    tb.add_item(eye)
    tb.restore
  end
end

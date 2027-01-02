# encoding: UTF-8
# 다빈 가구 - 하부장 (싱크대 아래 장). 칸을 왼쪽부터 골라 조합한다: 문장 · 서랍장 · 싱크볼장 · 인덕션장 · 식기세척기 칸
#   바닥에 놓인 네모 박스의 앞면을 클릭하면 (상부장 넣기 도구에서) 하부장으로 이어진다.
#   박스의 가로 = 전체 길이, 높이 = 상판 윗면 높이, 깊이 = 상판 깊이.
#   식기세척기 칸은 다빈 가전의 식기세척기 제품이 그대로 들어가고, 상판·걸레받이·위 마감판이 거기에 맞춰진다.
require 'sketchup.rb'
require 'json'
require 'fileutils'

module DabinFurniture
  module Lower
    MM = 1.0 / 25.4 unless defined?(MM)
    DICT = 'DabinFurniture' unless defined?(DICT)
    T = 18.0          # 통 판 두께
    DT = 18.0         # 문 두께
    BUMP = 2.0        # 통 앞과 문 사이
    BACK = 9.0        # 뒷판 두께
    GAP = 4.0         # 문 사이 틈 (EP 와의 틈도 같다)
    remove_const(:OVER) if const_defined?(:OVER)
    OVER = 0.0        # 상판이 문 앞으로 내민 길이 — 2026-12-30 부터 0 (상판과 문이 일직선. 예전에는 5)
    APRON = 30.0      # 상판 앞턱(졸리컷처럼 45도로 맞댄 앞판) 높이 - 상판 윗면에서 아래까지
    SINKS = [{ id: 'cp860', name: '백조 깜뽀르테 860', w: 860.0, d: 464.0, h: 200.0, iw: 820.0, idp: 420.0, r: 20.0, drain: 162.0 }].freeze
    KICK_IN = 45.0    # 걸레받이가 문 앞선에서 들어간 깊이
    CH = 30.0         # 목찬넬: 손 들어가는 입구 (문 위 끝과 상판 사이)
    CR = 25.0         # 목찬넬: 통 앞에서 더 들어간 깊이 (손 넣는 자리)
    MANG_W = 200.0    # 망장 기본 폭
    ET = 18.0         # EP 두께
    FIL = 18.0        # 코너 사이마감(휠라) 폭 - 양쪽 장에서 한 장씩 나와 안쪽 모서리에서 ㄱ자로 만난다
    DISH_W = 600.0    # 식기세척기 칸 폭 (LG 600~605, 삼성 최소 600)
    TYPES = { 'door' => '문장', 'drawer' => '서랍장', 'mang' => '망장', 'sink' => '싱크볼장', 'cook' => '인덕션장', 'robo' => '로봇청소기장', 'rice' => '밥솥장', 'dish' => '식기세척기' }.freeze
    # 예전 기본색 (모델에 이미 들어 있는 재질이 이 색 그대로면 새 밝은 색으로 바꿔 준다)
    OLD_COLORS = { body: [246, 246, 243], back: [236, 236, 232], shelf: [246, 246, 243], door: [200, 200, 198], ep: [200, 200, 198], fill: [200, 200, 198],
                   kick: [188, 188, 186], top: [232, 230, 226], chan: [172, 172, 170], chanh: [172, 172, 170], apron: [232, 230, 226] }.freeze
    COLORS = { body: [250, 250, 248], back: [243, 243, 240], shelf: [250, 250, 248], door: [240, 239, 235], ep: [240, 239, 235], fill: [240, 239, 235],
               kick: [228, 227, 222], top: [247, 246, 243], chan: [240, 239, 235], chanh: [240, 239, 235], apron: [247, 246, 243] }.freeze
    NAMES = { body: '통', back: '뒷판', shelf: '선반', door: '하부장 문', ep: '하부장 EP', fill: '하부장 마감판', kick: '걸레받이', top: '상판', chan: '목찬넬', chanh: '목찬넬', apron: '상판' }.freeze

    # 아일랜드 탭은 하부장과 같은 칸 구성·만드는 방식을 쓰되, 설정은 따로(isl_...) 기억한다
    def self.isl?
      return @fs unless @fs.nil?
      defined?(DabinFurniture::Hub) && DabinFurniture::Hub.respond_to?(:mode) && DabinFurniture::Hub.mode == 'island' ? true : false
    rescue StandardError
      false
    end

    def self.with_scope(isl)
      old = @fs; @fs = isl ? true : false
      yield
    ensure
      @fs = old
    end

    def self.pk(key); isl? ? key.sub('lower_', 'isl_') : key; end
    def self.scope; isl? ? 'island' : 'lower'; end
    def self.label; isl? ? '아일랜드' : '하부장'; end
    def self.save_mods(list)
      Sketchup.write_default(DICT, pk('lower_mods'), list.map { |m| { 't' => (m[:t] || m['t']).to_s, 'w' => (m[:w] || m['w']).to_f, 'n' => (m[:n] || m['n'] || 3).to_i, 'dn' => (m[:dn] || m['dn'] || 0).to_i } }.to_json.tr('"', "'"))
    end

    # 아일랜드 뒤 장(거실 쪽)의 칸 목록: 문장 · 서랍장 · 망장만. 비어 있으면 가로에 맞춰 문장으로 자동 배치한다
    def self.rear_list(list)
      return [] unless list.is_a?(Array)
      list.select { |m| m.is_a?(Hash) && %w[door drawer mang robo].include?((m['t'] || m[:t]).to_s) }.first(12).map do |m|
        { t: (m['t'] || m[:t]).to_s, w: [[(m['w'] || m[:w]).to_f, 0.0].max, 3000.0].min, n: (m['n'] || m[:n]).to_i == 2 ? 2 : 3, dn: [[(m['dn'] || m[:dn]).to_i, 0].max, 2].min }
      end
    end

    # 하부장의 뒤쪽(거실 쪽) 사용 설정 (아일랜드의 '뒤쪽 사용'과 같은 것)
    def self.rear_opts
      { seat: (Sketchup.read_default(DICT, 'lower_rear', 'none').to_s == 'back' ? 'back' : 'none'), sd: num('lower_rear_d', 300.0, 150.0, 600.0),
        rw: Sketchup.read_default(DICT, 'lower_rw', -1).to_f, rs: (Sketchup.read_default(DICT, 'lower_rs', 'l').to_s == 'r' ? 'r' : 'l'),
        rmods: rear_list((JSON.parse(Sketchup.read_default(DICT, 'lower_rmods', '[]').to_s.tr("'", '"')) rescue [])),
        rnc: Sketchup.read_default(DICT, 'lower_rnochan', 1).to_i == 1,
        cz: (%w[door robo].include?(Sketchup.read_default(DICT, 'lower_cz', 'none').to_s) ? Sketchup.read_default(DICT, 'lower_cz', 'none').to_s : 'none') }
    end

    # 뒤쪽이 벽에 막히지 않은 가로 범위 [x0, x1] (mm). 박스 뒷면 바로 밖에서 뒤로 쏴서 40 안에 무엇이 있으면 막힌 곳이다. 가장 긴 트인 구간 하나를 돌려준다
    def self.sense_back(model, plan, h, dd)
      w = plan[:w]; back = plan[:out].reverse
      open = []
      x = 25.0
      while x < w
        p0 = plan[:origin].offset(plan[:right], x * MM).offset(back, 3.0 * MM).offset(Z_AXIS, h * 0.6 * MM)
        hit = model.raytest([p0, back], true)
        open << x unless hit && p0.distance(hit[0]).to_f / MM < 40.0
        x += 50.0
      end
      return [0.0, 0.0] if open.empty?
      runs = []
      open.each { |v| runs.last && (v - runs.last[1]).abs < 50.5 ? runs.last[1] = v : runs << [v, v] }
      a, b = runs.max_by { |q| q[1] - q[0] }
      [a <= 25.5 ? 0.0 : a - 25.0, b >= w - 50.5 ? w : b + 25.0]
    rescue StandardError => e
      DabinFurniture.log("뒤쪽 벽 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 박스의 왼쪽·오른쪽 끝이 트여 있는가 (벽이나 다른 가구에 닿아 있지 않은가). [왼쪽, 오른쪽] — 트인 끝에는 EP 가 필요하다
    def self.sense_ends(model, plan, h, dd)
      [[plan[:right].reverse, 0.0], [plan[:right], plan[:w]]].map do |dir, x|
        hits = [0.25, 0.5, 0.75].count do |k|
          p0 = plan[:origin].offset(plan[:right], x * MM).offset(dir, 3.0 * MM).offset(plan[:out], dd * k * MM).offset(Z_AXIS, h * 0.6 * MM)
          hit = model.raytest([p0, dir], true)
          hit && p0.distance(hit[0]).to_f / MM < 40.0
        end
        hits < 2
      end
    rescue StandardError => e
      DabinFurniture.log("끝 트임 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 아일랜드 설정: 바의자 자리(없음 · 뒤쪽 · 왼쪽 끝 · 오른쪽 끝)와 그 크기, 옆 마감(상판 내림 · EP · 없음)
    # 적어 둔 설정(cfg 의 'isl')에서 단이 진 아일랜드의 모양을 읽는다 → { x0, x1, d1 } 또는 nil
    def self.step_of(iv)
      sv = iv.is_a?(Hash) ? iv['step'] : nil
      return nil unless sv.is_a?(Hash) && sv['x1'].to_f - sv['x0'].to_f > 1.0 && sv['d1'].to_f > 1.0
      { x0: sv['x0'].to_f, x1: sv['x1'].to_f, d1: sv['d1'].to_f, front: [true, 1, '1'].include?(sv['front']) }
    end

    def self.isl_opts
      seat = Sketchup.read_default(DICT, 'isl_seat', 'back').to_s
      seat = 'back' unless %w[none back door l r].include?(seat)
      side = Sketchup.read_default(DICT, 'isl_side', 'wf').to_s
      side = 'wf' unless %w[wf ep none].include?(side)
      { seat: seat, sd: num('isl_seat_d', 300.0, 150.0, 600.0), sw: num('isl_seat_w', 800.0, 300.0, 2500.0), bd: num('isl_back_d', 300.0, 280.0, 600.0), side: side, rw: Sketchup.read_default(DICT, 'isl_rw', -1).to_f, rs: (Sketchup.read_default(DICT, 'isl_rs', 'l').to_s == 'r' ? 'r' : 'l'),
        rmods: rear_list((JSON.parse(Sketchup.read_default(DICT, 'isl_rmods', '[]').to_s.tr("'", '"')) rescue [])),
        nk: Sketchup.read_default(DICT, 'isl_nokick', 0).to_i == 1, nc: Sketchup.read_default(DICT, 'isl_nochan', 0).to_i == 1,
        rnc: Sketchup.read_default(DICT, 'isl_rnochan', 1).to_i == 1 }      # 거실 쪽 목찬넬은 따로 (기본 없음)
    end

    def self.num(key, default, lo, hi)
      v = Sketchup.read_default(DICT, key, default).to_f
      v >= lo && v <= hi ? v : default
    end

    # 한 번만: 2026-12-23 에 잘못 들어간 '문장만 여러 칸' 구성(박스를 클릭할 때 덮어쓴 것)을 원래 기본 구성으로 되돌린다
    begin
      if Sketchup.read_default(DICT, 'lower_fix_1223', 0).to_i != 1
        Sketchup.write_default(DICT, 'lower_fix_1223', 1)
        lst = JSON.parse(Sketchup.read_default(DICT, 'lower_mods', '').to_s.tr("'", '"')) rescue nil
        if lst.is_a?(Array) && lst.size >= 6 && lst.all? { |m| m.is_a?(Hash) && m['t'].to_s == 'door' && m['w'].to_f.zero? }
          Sketchup.write_default(DICT, 'lower_mods', [{ 't' => 'door', 'w' => 0 }, { 't' => 'sink', 'w' => 0 }, { 't' => 'dish', 'w' => 0 }, { 't' => 'mang', 'w' => 200 }, { 't' => 'drawer', 'w' => 600 }].to_json.tr('"', "'"))
        end
      end
    rescue StandardError
      nil
    end

    def self.mods
      raw = Sketchup.read_default(DICT, pk('lower_mods'), '').to_s.tr("'", '"')
      list = begin
        JSON.parse(raw)
      rescue StandardError
        nil
      end
      list = nil unless list.is_a?(Array)          # 빈 목록([])은 그대로 빈 것이다 (초기화했거나 다 뺀 상태). 저장된 것이 아예 없을 때만 기본 구성
      list ||= [{ 't' => 'door', 'w' => 0 }, { 't' => 'drawer', 'w' => 0 }, { 't' => 'door', 'w' => 0 }] if isl?
      list ||= [{ 't' => 'door', 'w' => 0 }, { 't' => 'sink', 'w' => 0 }, { 't' => 'dish', 'w' => 0 }, { 't' => 'mang', 'w' => 200 }, { 't' => 'drawer', 'w' => 600 }]
      list.select { |m| m.is_a?(Hash) && TYPES.key?(m['t'].to_s) }.first(12).map { |m| { t: m['t'].to_s, w: [[m['w'].to_f, 0.0].max, 3000.0].min, n: m['n'].to_i == 2 ? 2 : 3, dn: [[m['dn'].to_i, 0].max, 3].min } }      # (void = 아일랜드 단계 화면에서 통을 빼고 남긴 빈 자리)
    end

    # 식기세척기 제품 (다빈 가전에서 마지막으로 고른 것). 가전 루비가 없으면 nil
    def self.dish(id = nil)
      return nil unless defined?(::DabinAppliance::Dish)
      f = id.to_s.empty? ? ::DabinAppliance::Dish.pick : ::DabinAppliance::Dish.find(id)
      toe = { 'lg_bi' => 150.0, 'lg_de' => 100.0, 'lg_fs' => 0.0, 'ss_bi' => 106.0, 'ss_ao' => 109.0 }[f[:id]] || 100.0
      { id: f[:id], name: ::DabinAppliance::Dish.full_name(f), w: f[:w], h: f[:h], d: f[:d], toe: toe, fam: f }
    end

    SINK_TAB = '싱크볼' unless defined?(SINK_TAB)          # 소스 보관함에서 싱크볼을 가져오는 탭

    # 고를 수 있는 싱크볼: 소스 보관함 '싱크볼' 탭에 있는 것 전부 (보관함에 넣으면 자동으로 옵션에 생긴다) → [{ id:, name: }]
    def self.sink_list
      return [] unless defined?(::DabinLibrary) && ::DabinLibrary.respond_to?(:items)
      ::DabinLibrary.items(SINK_TAB).map { |nm| { id: "lib:#{nm}", name: nm.sub(/\s*싱크볼\z/, '') } }
    rescue StandardError
      []
    end

    # 싱크볼 하나의 치수 (id 로). 보관함 싱크볼은 소스 파일에서 직접 잰다. 예전 싱크볼(cp860)로 만든 하부장도 고칠 수 있게 그 id 는 계속 알아본다
    def self.sink_by(id)
      id = id.to_s
      return SINKS.find { |q| q[:id] == id } unless id.start_with?('lib:')
      nm = id[4..-1]
      return nil unless sink_list.any? { |q| q[:id] == id }
      path = File.join(::DabinLibrary.root, SINK_TAB, "#{nm}.skp")
      return nil unless File.exist?(path)
      dm = sink_dims(nm, path)
      dm ? dm.merge(id: id, name: nm.sub(/\s*싱크볼\z/, ''), lib: nm, path: path, drain: 162.0) : nil
    rescue StandardError => e
      DabinFurniture.log("싱크볼 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 보관함 싱크볼의 치수: 한 번 잰 것은 루비 폴더(sink/_lib.json)에 적어 두고 다시 쓴다 (파일이 바뀌면 다시 잰다)
    def self.sink_dims(nm, path)
      mt = File.mtime(path).to_i
      @sink_dims ||= begin
        JSON.parse(File.read(File.join(File.dirname(__FILE__), 'sink', '_lib.json'), mode: 'r:UTF-8'))
      rescue StandardError
        {}
      end
      c = @sink_dims[nm]
      return c.reject { |k, _v| k == 'mt' }.map { |k, v| [k.to_sym, v] }.to_h if c.is_a?(Hash) && c['mt'] == mt && c['w'].to_f > 0
      d = sink_load(Sketchup.active_model, nm, path, mt)
      return nil unless d
      m = sink_measure(d)
      return nil unless m
      @sink_dims[nm] = m.map { |k, v| [k.to_s, v] }.to_h.merge('mt' => mt)
      begin
        dir = File.join(File.dirname(__FILE__), 'sink')
        FileUtils.mkdir_p(dir)
        File.write(File.join(dir, '_lib.json'), JSON.generate(@sink_dims), mode: 'w:UTF-8')
      rescue StandardError => e
        DabinFurniture.log("싱크볼 치수 적기 오류: #{e.class}: #{e.message}")
      end
      m
    end

    # 보관함 싱크볼 소스를 모델에 불러온다 (이미 불러 둔 같은 파일이면 그것을 쓴다)
    def self.sink_load(model, nm, path, mt = nil)
      mt ||= File.mtime(path).to_i
      tag = "lib:#{nm}:#{mt}"
      d = model.definitions.find { |x| x.valid? && x.get_attribute(DICT, 'sink') == tag }
      return d if d
      d = begin
        model.definitions.load(path, allow_newer: true)
      rescue ArgumentError
        model.definitions.load(path)
      end
      d.set_attribute(DICT, 'sink', tag) if d
      d
    rescue StandardError => e
      DabinFurniture.log("싱크볼 소스 불러오기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 소스에서 치수를 잰다 (mm): 겉 크기 w·d·h, 윗테두리 안쪽 구멍 iw·idp 와 모서리 둥글기 r,
    #   소스 기준점에서 구멍 한가운데(윗테두리 높이)까지 ox·oy·oz, 가로가 세로보다 짧게 저장된 소스면 rot = 1 (90도 돌려 넣는다)
    def self.sink_measure(d)
      pts = []; loops = []
      walk = lambda do |ents, tr, depth|
        ents.each do |e|
          if e.is_a?(Sketchup::Face)
            e.vertices.each { |v| pts << v.position.transform(tr) }
            loops << [e, tr] if e.loops.size > 1 && e.normal.transform(tr).z.abs > 0.99
          elsif depth < 4 && (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance))
            walk.call(e.definition.entities, tr * e.transformation, depth + 1)
          end
        end
      end
      walk.call(d.entities, Geom::Transformation.new, 0)
      return nil if pts.size < 8
      xs = pts.map { |q| q.x.to_f / MM }; ys = pts.map { |q| q.y.to_f / MM }; zs = pts.map { |q| q.z.to_f / MM }
      w = xs.max - xs.min; dp = ys.max - ys.min; h = zs.max - zs.min
      # 윗테두리(맨 위 높이)의 평평한 면에 뚫린 구멍 = 볼 안쪽
      inner = nil
      loops.each do |f, tr|
        next unless (f.vertices.first.position.transform(tr).z.to_f / MM - zs.max).abs < 3.0
        f.loops.each do |lp|
          next if lp.outer?
          ip = lp.vertices.map { |v| q = v.position.transform(tr); [q.x.to_f / MM, q.y.to_f / MM] }
          ar = (ip.map(&:first).max - ip.map(&:first).min) * (ip.map(&:last).max - ip.map(&:last).min)
          inner = [ar, ip] if inner.nil? || ar > inner[0]
        end
      end
      if inner && inner[0] > w * dp * 0.4
        ip = inner[1]
        ix0, ix1 = ip.map(&:first).minmax; iy0, iy1 = ip.map(&:last).minmax
        side = ip.select { |x, _y| (x - ix0).abs < 0.5 }.map(&:last)
        r = side.size >= 2 ? [side.min - iy0, 0.0].max : 20.0
      else                                   # 윗테두리 면이 없는 소스: 벽 두께 20 으로 본다
        ix0 = xs.min + 20.0; ix1 = xs.max - 20.0; iy0 = ys.min + 20.0; iy1 = ys.max - 20.0
        r = 20.0
      end
      iw = ix1 - ix0; idp = iy1 - iy0
      r = [[r, 0.0].max, [iw, idp].min / 2.0 - 1.0].min
      rot = w < dp - 1.0 ? 1 : 0
      out = { w: w, d: dp, h: h, iw: iw, idp: idp, r: r, ox: (ix0 + ix1) / 2.0, oy: (iy0 + iy1) / 2.0, oz: zs.max, rot: rot }
      out[:w], out[:d], out[:iw], out[:idp] = dp, w, idp, iw if rot == 1
      out.each { |k, v| out[k] = v.round(2) if v.is_a?(Float) }
      out
    rescue StandardError => e
      DabinFurniture.log("싱크볼 치수 재기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 고른 싱크볼 (없음이면 nil)
    def self.sink
      id = Sketchup.read_default(DICT, pk('lower_sink'), 'none').to_s      # 기본은 '없음'. 설정창에서 고르면 싱크볼장에 들어가고 상판이 그 자리만큼 뚫린다
      id.start_with?('lib:') ? sink_by(id) : nil                          # (예전 싱크볼은 옵션에서 뺐다 — 골라 둔 것이 그것이면 '없음')
    end

    # 다빈 가전에서 마지막으로 고른 인덕션 (가전 루비가 없으면 nil)
    def self.cook
      defined?(::DabinAppliance::Cook) ? ::DabinAppliance::Cook.pick : nil
    rescue StandardError
      nil
    end

    # 모서리가 둥근 네모의 점들 [[x, y]] (반시계)
    def self.rr(cx, cy, w, d, r, n = 6)
      pts = []
      [[1, 1, 0], [-1, 1, 90], [-1, -1, 180], [1, -1, 270]].each do |sx, sy, a0|
        ox = cx + sx * (w / 2.0 - r); oy = cy + sy * (d / 2.0 - r)
        (0..n).each { |i| a = (a0 + 90.0 * i / n) * Math::PI / 180.0; pts << [ox + r * Math.cos(a), oy + r * Math.sin(a)] }
      end
      pts
    end

    # 다빈 가전에서 마지막으로 고른 로봇청소기 (가전 루비가 없으면 nil)
    # 로봇청소기장에 넣을 제품: 하부장 설정에서 고른 것, 없으면 다빈 가전에서 마지막으로 고른 것 (가전 루비가 없으면 nil)
    def self.robo
      return nil unless defined?(::DabinAppliance::Robo)
      id = Sketchup.read_default(DICT, pk('lower_robo'), '').to_s
      ::DabinAppliance::Robo::LIST.find { |f| f[:id] == id } || ::DabinAppliance::Robo.pick
    rescue StandardError
      nil
    end

    # 로봇청소기를 같이 넣을지 ('none' 이면 자리만 만든다)
    def self.robo_put?
      Sketchup.read_default(DICT, pk('lower_robo'), '').to_s != 'none'
    end

    FAUCET_TAB = '주방수전' unless defined?(FAUCET_TAB)      # 소스 보관함에서 수전을 가져오는 탭

    # 소스 보관함의 주방수전 목록 (보관함 루비가 없으면 빈 목록)
    def self.faucets
      defined?(::DabinLibrary) && ::DabinLibrary.respond_to?(:items) ? ::DabinLibrary.items(FAUCET_TAB) : []
    rescue StandardError
      []
    end

    # 고른 수전 이름 (없음이면 nil). 싱크볼을 넣을 때 그 뒤 상판 위에 같이 놓인다
    def self.faucet
      nm = Sketchup.read_default(DICT, pk('lower_faucet'), 'none').to_s
      faucets.include?(nm) ? nm : nil
    end

    def self.opts
      return { top_t: num('isl_top_t', 12.0, 5.0, 60.0), kick_h: num('isl_kick_h2', 100.0, 50.0, 250.0), ep_l: false, ep_r: false, mods: mods, dish: dish, sink: sink, faucet: faucet, cook: cook,
               robo: robo, robo_put: robo_put?, back: false, isl: isl_opts } if isl?
      { top_t: num('lower_top_t', 12.0, 5.0, 60.0), kick_h: num('lower_kick_h2', 100.0, 50.0, 250.0),
        ep_l: Sketchup.read_default(DICT, 'lower_ep_l', 0).to_i == 1, ep_r: Sketchup.read_default(DICT, 'lower_ep_r', 0).to_i == 1, mods: mods, dish: dish, sink: sink, faucet: faucet, cook: cook, robo: robo, robo_put: robo_put?,
        back: Sketchup.read_default(DICT, 'lower_back', 0).to_i == 1,
        nk: Sketchup.read_default(DICT, 'lower_nokick', 0).to_i == 1, nc: Sketchup.read_default(DICT, 'lower_nochan', 0).to_i == 1, rear: rear_opts }
    end

    # 코너 찾기: 직각으로 놓인 다른 하부장을 보고 왼쪽·오른쪽 끝이 코너인지 정한다 (상부장과 같은 규칙)
    #   옆 장이 이 장의 끝을 벽에서부터 가로막고 있으면 → :butt · 옆 장이 이 장 앞면 끝에 붙어 있으면 → :blind
    def self.sense(model, plan, h, dd, skip = [])
      res = { l: nil, r: nil, nb: [], lg: [] }       # nb = 코너에서 만난 하부장 · lg = 코너에서 만난 아직 안 만든 다리 박스
      w = plan[:w]
      at = lambda { |p| v = p - plan[:origin]; [(v % plan[:right]) / MM, (v % plan[:out]) / MM, v.z.to_f / MM] }
      et = DabinFurniture.et
      recs = []                                  # 볼 대상: 맨 위의 하부장 · 세트(코너로 이어 한 묶음이 된 것)에 적혀 있는 다리들 · ㄱ자 박스에서 나눠 둔 아직 안 만든 다리
      model.active_entities.grep(Sketchup::Group).each do |g|
        next unless g.valid?
        kind = g.get_attribute(DICT, 'kind')
        if kind == 'set'
          legs_of(g).each { |lg| recs << { made: !lg['pend'], tw: et * g.transformation * Geom::Transformation.new(lg['t']), dim: lg['dim'], xa: lg['xa'], xb: lg['xb'], ref: nil, uid: lg['uid'] } }
        elsif kind == 'lower'
          recs << { made: true, tw: et * g.transformation, dim: g.get_attribute(DICT, 'dim'), xa: g.get_attribute(DICT, 'xa'), xb: g.get_attribute(DICT, 'xb'), ref: g, uid: g.get_attribute(DICT, 'uid') }
        elsif kind.nil? && g.get_attribute(DICT, 'leg')
          pd = g.get_attribute(DICT, 'pdim'); ptr = g.get_attribute(DICT, 'ptr')
          if pd.is_a?(Array) && ptr.is_a?(Array) && ptr.size == 16      # 자리·크기를 적어 둔 다리 박스
            recs << { made: false, tw: et * g.transformation * Geom::Transformation.new(ptr), dim: pd, ref: g, uid: g.get_attribute(DICT, 'uid') }
          else
            recs << { made: false, tw: et * g.transformation, dim: nil, ref: g, uid: nil }
          end
        end
      end
      recs.each do |rc|
        g = rc[:ref]; tw = rc[:tw]; made = rc[:made]
        next if (g && skip.include?(g)) || (rc[:uid] && skip.include?(rc[:uid]))
        next if rc[:dim] && ((tw.xaxis.normalize % plan[:right]).abs > 0.2 || tw.zaxis.normalize.z < 0.9)      # 직각으로 놓인 것만 (방향을 모르는 박스는 차지한 자리로만 본다)
        dim = rc[:dim]; xa = rc[:xa]; xb = rc[:xb]
        pts = if dim.is_a?(Array) && dim.size == 3
                [(xa || 0.0).to_f, (xb || dim[0]).to_f].flat_map { |x| [0.0, -dim[2].to_f].flat_map { |y| [0.0, dim[1].to_f].map { |z| Geom::Point3d.new(x * MM, y * MM, z * MM).transform(tw) } } }
              else
                bb = g.definition.bounds; (0..7).map { |i| bb.corner(i).transform(tw) }
              end
        q = pts.map { |p| at.call(p) }
        xs = q.map { |v| v[0] }.minmax; ds = q.map { |v| v[1] }.minmax; zs = q.map { |v| v[2] }.minmax
        next if [zs[1], h].min - [zs[0], 0.0].max < 100.0
        [[:l, xs[0], xs[1]], [:r, w - xs[1], w - xs[0]]].each do |side, a, b|
          c = nil
          if ds[0] >= dd - 60.0 && ds[0] <= dd + 100.0 && a >= -400.0 && a <= 800.0 && b >= 150.0 && b - a >= 150.0 && b - a <= 1100.0 && b < w - 250.0
            c = { t: :blind, bw: b.round(1), fl: a.abs < 1.5 }
          elsif ds[0] <= 60.0 && ds[1] >= dd - 60.0 && b >= -100.0 && b <= 1100.0 && b - a >= 150.0 && b < w - 250.0
            c = { t: :butt, x: [b, 0.0].max.round(1), fl: ds[0].abs < 1.5 }
          end
          next unless c
          res[side] ||= c
          res[:nb] << g unless !made || g.nil? || res[:nb].include?(g)
          res[:lg] << g unless made || g.nil? || res[:lg].include?(g)
        end
      end
      res
    rescue StandardError => er
      DabinFurniture.log("하부장 코너 찾기 오류: #{er.class}: #{er.message}")
      { l: nil, r: nil, nb: [], lg: [] }
    end

    # 묶음에 적어 둔 설정(cfg)으로 옵션을 만든다 (설정창 값은 건드리지 않는다)
    def self.opts_from(cfg)
      o = with_scope(cfg.is_a?(Hash) && cfg['isl'].is_a?(Hash)) { Lower.opts }      # 그 가구가 아일랜드였는지는 적어 둔 설정으로 정한다 (지금 탭과 상관없이)
      return o unless cfg.is_a?(Hash)
      if (iv = cfg['isl']).is_a?(Hash)
        o[:isl] = { seat: (%w[none back door l r].include?(iv['seat'].to_s) ? iv['seat'].to_s : 'none'), sd: [[iv['sd'].to_f, 150.0].max, 600.0].min, sw: [[iv['sw'].to_f, 300.0].max, 2500.0].min, bd: [[(iv['bd'] || 300.0).to_f, 280.0].max, 600.0].min, nk: [true, 1, '1'].include?(iv['nk']), nc: [true, 1, '1'].include?(iv['nc']), rnc: [true, 1, '1'].include?(iv.key?('rnc') ? iv['rnc'] : iv['nc']), rmods: rear_list(iv['rm']), rw: (iv.key?('rw') && !iv['rw'].nil? ? iv['rw'].to_f : -1.0), rs: (iv['rs'].to_s == 'r' ? 'r' : 'l'),
                    side: (%w[wf ep none].include?(iv['side'].to_s) ? iv['side'].to_s : 'none') }
        o[:isl][:step] = Lower.step_of(iv)
        o[:isl][:rh] = iv['rh'].to_s if %w[push chan knob pull].include?(iv['rh'].to_s)      # 아일랜드 거실 쪽 장의 손잡이
        o[:isl][:rk] = iv['rk'].to_f if iv['rk'].to_f > 0.0          # 아일랜드 거실 쪽 장의 걸레받이 높이 (없으면 걸레받이 없이)
      end
      if cfg['mods'].is_a?(Array)
        o[:mods] = cfg['mods'].select { |m| m.is_a?(Hash) && (TYPES.key?(m['t'].to_s) || m['t'].to_s == 'void') }.first(12).map { |m| { t: m['t'].to_s, w: [[m['w'].to_f, 0.0].max, 3000.0].min, n: m['n'].to_i == 2 ? 2 : 3, dn: [[m['dn'].to_i, 0].max, 3].min } }
      end
      o[:top_t] = cfg['top_t'].to_f if cfg['top_t'].to_f >= 5.0
      o[:kick_h] = cfg['kick_h'].to_f if cfg['kick_h'].to_f >= 50.0
      o[:ep_l] = cfg['ep_l'].to_i == 1 if cfg.key?('ep_l')
      o[:ep_r] = cfg['ep_r'].to_i == 1 if cfg.key?('ep_r')
      o[:rnd_l] = cfg['rnd_l'].to_i == 1; o[:rnd_r] = cfg['rnd_r'].to_i == 1; o[:rad] = cfg['rad'].to_f      # 끝 라운드는 그 장을 만들 때의 값 그대로 (적혀 있지 않은 예전 장은 없음)
      o[:back] = cfg['back'].to_i == 1 if cfg.key?('back')
      o[:cend] = cfg['cend'].map { |v| v.to_i == 1 } if cfg['cend'].is_a?(Array)      # (도안) 트인 멍장 끝 마감
      o[:czsame] = true if cfg['czsame'].to_i == 1
      o[:side] = cfg['side'].to_s if %w[sur wf].include?(cfg['side'].to_s)          # 양쪽 마감 종류 (서라운딩 · 상판 내림)
      o[:so_l] = cfg['so_l'].to_i == 1 if cfg.key?('so_l')          # 서라운딩을 세운 끝이 벽 없이 트여 있는가 (트여 있으면 옆도 판으로 막는다)
      o[:so_r] = cfg['so_r'].to_i == 1 if cfg.key?('so_r')
      o[:gk] = [cfg['gk'][0].to_i == 1, cfg['gk'][1].to_i == 1] if cfg['gk'].is_a?(Array)
      o[:gke] = [cfg['gke'][0].to_f, cfg['gke'][1].to_f] if cfg['gke'].is_a?(Array)      # ㄱ자 코너장: 옆 장 코너 문 통의 폭 (밑판 · 선반을 거기까지 ㄱ자 한 장으로 짠다)      # ㄱ자 코너장 (코너 활용): 문 쪽에서 볼 때 [왼쪽 끝, 오른쪽 끝] 이 그 코너인가
      o[:czep] = cfg['czep'].to_i == 1 if cfg.key?('czep') && !cfg['czep'].nil?      # 거실 쪽 코너장 바깥 끝의 EP
      o[:cone] = true if cfg['cone'].to_i == 1               # 코너 통: 가려지는 자리(멍장)와 옆 문장을 한 통으로 만든다 (상부장의 코너 통처럼)
      o[:cuse] = true if cfg['cuse'].to_i == 1               # 코너장(앞에서 쓰기): 멍장과 옆 칸의 속을 튼다
      o[:cznk] = true if cfg['cznk'].to_i == 1               # 거실 쪽에서 여는 멍장: 걸레받이 없음
      o[:czh] = cfg['czh'].to_s if %w[chan knob pull push].include?(cfg['czh'].to_s)      # 거실 쪽 코너장의 손잡이를 따로 고른 경우
      o[:handle] = cfg['handle'].to_s if %w[chan bevel knob pull push].include?(cfg['handle'].to_s)      # 손잡이 (적혀 있지 않은 예전 하부장은 목찬넬)
      unless o[:isl]
        o[:nk] = [true, 1, '1'].include?(cfg['nk']); o[:nc] = [true, 1, '1'].include?(cfg['nc'])      # (적혀 있지 않은 예전 하부장은 둘 다 있음)
        rv = cfg['rear']
        o[:rear] = rv.is_a?(Hash) ? { seat: (rv['seat'].to_s == 'none' ? 'none' : 'back'), cz: (%w[door robo].include?(rv['cz'].to_s) ? rv['cz'].to_s : 'none'), sd: [[rv['sd'].to_f, 150.0].max, 600.0].min, rw: (rv['rw'].nil? ? -1.0 : rv['rw'].to_f), rs: (rv['rs'].to_s == 'r' ? 'r' : 'l'), rmods: rear_list(rv['rm']), rnc: [true, 1, '1'].include?(rv['rnc']) } :
                                    (o[:rear] || rear_opts).merge(seat: 'none', cz: 'none')
        o[:rexp] = rv['exp'] if rv.is_a?(Hash) && rv['exp'].is_a?(Array)
        o[:eopen] = rv['eo'] if rv.is_a?(Hash) && rv['eo'].is_a?(Array)
      end
      o[:sink] = sink_by(cfg['sink']) if cfg.key?('sink')          # (그 하부장을 만들 때 쓴 싱크볼 그대로 — 예전 싱크볼도)
      o[:faucet] = (faucets.include?(cfg['faucet'].to_s) ? cfg['faucet'].to_s : nil) if cfg.key?('faucet')
      # 하부장 단계 화면에서 고른 가전 제품 (인덕션 · 식기세척기)
      if !cfg['cookid'].to_s.empty? && defined?(::DabinAppliance::Cook) && (cf = ::DabinAppliance::Cook.find(cfg['cookid']))
        o[:cook] = (o[:cook] || ::DabinAppliance::Cook.pick).merge(fam: cf, color: cf[:color])
      end
      o[:dish] = (dish(cfg['dishid']) || o[:dish]) unless cfg['dishid'].to_s.empty?
      if cfg.key?('robo') && o.key?(:robo_put)
        o[:robo_put] = cfg['robo'].to_s != 'none'
        rf = defined?(::DabinAppliance::Robo) ? ::DabinAppliance::Robo::LIST.find { |f| f[:id] == cfg['robo'].to_s } : nil
        o[:robo] = rf if rf
      end
      o
    end

    # ㄱ자·ㄷ자 덩어리의 남은 다리(네모)를 자동으로 만들 자리로 읽는다: 앞면 = 방금 만든 다리(rect)가 와서 맞닿는 긴 변.
    #   돌려주는 것: [plan, 깊이] 또는 nil (네모가 아니거나 맞닿는 변을 못 찾으면)
    def self.auto_plan(rect, pts)
      return nil unless pts.size == 4
      cen = Geom::Point3d.new(pts.sum { |q| q.x.to_f } / 4.0, pts.sum { |q| q.y.to_f } / 4.0, pts[0].z)
      best = nil
      4.times do |i|
        a = pts[i]; b = pts[(i + 1) % 4]
        dir = b - a
        next if dir.length.to_f < 100.0 * MM
        dir.normalize!
        # rect 의 꼭짓점 가운데 이 변 위(선 위 · 구간 안)에 있는 것이 둘 이상이면 맞닿은 변
        on = rect.count do |q|
          v = q - a; t = v % dir
          off = (v - Geom::Vector3d.new(dir.x * t, dir.y * t, dir.z * t)).length.to_f
          off < 1.0 * MM && t > -1.0 * MM && t < a.distance(b) + 1.0 * MM
        end
        next if on < 2
        mid = Geom::Point3d.linear_combination(0.5, a, 0.5, b)
        out = mid - cen
        out = Geom::Vector3d.new(out.x, out.y, 0)
        next if out.length.to_f < 1.0e-9
        out.normalize!
        best = out
        break
      end
      return nil unless best
      right = Z_AXIS * best
      rs = pts.map { |q| (q - pts[0]) % right }; os = pts.map { |q| (q - pts[0]) % best }
      w = (rs.max - rs.min) / MM; d = (os.max - os.min) / MM
      return nil if w < 300.0 || d < 250.0
      [{ origin: pts[0].offset(right, rs.min).offset(best, os.min), right: right, out: best, w: w }, d]
    rescue StandardError
      nil
    end

    # 자동으로 만드는 다리의 칸 구성: 문장만, 한 칸에 500 안팎
    def self.auto_mods(w)
      n = [[(w / 800.0).round, 1].max, 12].min      # 한 통에 문 2짝 (통 폭 800 안팎)
      Array.new(n) { { t: 'door', w: 0.0, n: 3, dn: 0 } }
    end

    # 세트 = 코너로 이어진 하부장들(ㄱ자·ㄷ자)을 한 덩어리 묶음으로 합친 것. 안에는 부재가 바로 들어 있고(다리별 묶음 없음),
    # 다리마다의 크기·설정·자리는 세트에 적어 둔다 → 고칠 때는 그 기록으로 다리를 다시 만들어 놓고(unwrap) 끝나면 다시 합친다(wrap).
    def self.legs_of(set)
      v = JSON.parse(set.get_attribute(DICT, 'legs').to_s)
      v.is_a?(Array) ? v.select { |q| q.is_a?(Hash) && q['dim'].is_a?(Array) && q['t'].is_a?(Array) && q['t'].size == 16 } : []
    rescue StandardError
      []
    end

    # 세트 안에서 그 점이 놓인 다리를 '고칠 박스'로 읽는다
    def self.read_leg(model, set, pt)
      host = DabinFurniture.et * set.transformation
      best = nil
      legs_of(set).each do |lg|
        tw = host * Geom::Transformation.new(lg['t'])
        q = pt.transform(tw.inverse)
        x = q.x.to_f / MM; y = -q.y.to_f / MM; z = q.z.to_f / MM
        w, h, d = lg['dim'].map(&:to_f)
        xa = (lg['xa'] || 0.0).to_f; xb = (lg['xb'] || w).to_f
        next unless x > xa - 30.0 && x < xb + 30.0 && y > -30.0 && y < d + 30.0 && z > -30.0 && z < h + 30.0
        cfg = begin
          JSON.parse(lg['cfg'].to_s)
        rescue StandardError
          nil
        end
        next unless cfg.is_a?(Hash) || lg['pend']
        right = Geom::Vector3d.new(tw.xaxis.x, tw.xaxis.y, 0); out = Geom::Vector3d.new(-tw.yaxis.x, -tw.yaxis.y, 0)
        next if right.length.to_f < 1.0e-9 || out.length.to_f < 1.0e-9
        right.normalize!; out.normalize!
        cand = if lg['pend'] then { ents: [set], plan: { origin: tw.origin, right: right, out: out, w: w }, h: h, d: d, pendleg: true, uid: lg['uid'] }      # 아직 안 만든 다리 (박스 그대로)
               else { ents: [set], plan: { origin: tw.origin, right: right, out: out, w: w }, h: h, d: d, edit: true, old: false, cfg: cfg, uid: lg['uid'] }
               end
        inside = x >= xa && x <= xb
        best = cand if best.nil? || inside
        break if inside
      end
      best
    rescue StandardError => er
      DabinFurniture.log("세트 다리 읽기 오류: #{er.class}: #{er.message}")
      nil
    end

    # 세트 풀기: 새로 만들거나 고칠 자리 근처의 세트를, 적어 둔 기록으로 다리별 하부장으로 다시 만들어 놓는다 (끝나면 wrap_sets 가 다시 합친다)
    def self.unwrap_sets(model, plan, h, dd)
      ae = model.active_entities
      et = DabinFurniture.et
      near = Geom::BoundingBox.new
      [[-150.0, -150.0], [plan[:w] + 150.0, -150.0], [plan[:w] + 150.0, dd + 150.0], [-150.0, dd + 150.0]].each do |x, d|
        [-50.0, h + 50.0].each { |z| q = plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], d * MM); near.add((et.inverse * Geom::Point3d.new(q.x, q.y, q.z + z * MM))) }
      end
      ae.grep(Sketchup::Group).select { |g| g.valid? && g.get_attribute(DICT, 'kind') == 'set' && !g.bounds.intersect(near).empty? }.each do |set|
        legs = legs_of(set)
        next if legs.empty?
        host = et * set.transformation
        m = set.material; ly = set.layer
        sid = set.get_attribute(DICT, 'sid')
        if sid                                       # 딸린 상판 객체: 다리마다 다시 만들어지므로 지운다 (입혀 둔 색은 기억했다가 다시 입힌다)
          @topmat ||= {}
          ae.grep(Sketchup::Group).select { |q| q.valid? && q.get_attribute(DICT, 'kind') == 'top' && q.get_attribute(DICT, 'of') == sid }.each do |tg|
            legs.each { |lg| @topmat[lg['uid']] = tg.material if lg['uid'] && tg.material }
            tg.erase!
          end
        end
        set.erase!
        made = []
        legs.each do |lg|
          tw = host * Geom::Transformation.new(lg['t'])
          w, hh, d = lg['dim'].map(&:to_f)
          pl = { origin: tw.origin, right: tw.xaxis.normalize, out: tw.yaxis.normalize.reverse, w: w }
          if lg['pend']                              # 아직 안 만든 다리: 박스로 되살린다
            leg_box(model, pl, hh, d, lg['uid'])
            next
          end
          cfg = begin
            JSON.parse(lg['cfg'].to_s)
          rescue StandardError
            {}
          end
          rbs = own_robots(model, pl, d)
          model.entities.erase_entities(rbs) unless rbs.empty?
          Build.build(model, pl, hh, d, opts_from(cfg), [], false)
          g = Build.last
          next unless g && g.valid?
          g.set_attribute(DICT, 'uid', lg['uid']) if lg['uid']
          g.material = m if m && m.valid?
          g.layer = ly if ly && ly.valid?
          made << g
        end
        made.each { |g| Build.rebuild(model, g) if g.valid? }       # 다리끼리 코너를 다시 맞춘다
      end
    rescue StandardError => er
      DabinFurniture.log("세트 풀기 오류: #{er.class}: #{er.message} | #{(er.backtrace || []).first(3).join(' | ')}")
    end

    # 아직 안 만든 다리를 박스 묶음으로 만든다 (자리·크기를 적어 둔다 → 세트에 같이 들어갔다가, 클릭하면 그때 만든다)
    def self.leg_box(model, plan, h, dd, uid = nil, g = nil)
      tr = Geom::Transformation.axes(plan[:origin], plan[:right], plan[:out].reverse, Z_AXIS)
      if g.nil?
        g = model.active_entities.add_group
        pts = [[0.0, 0.0], [plan[:w], 0.0], [plan[:w], dd], [0.0, dd]].map { |x, d| q = plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], d * MM); DabinFurniture.et.inverse * q }
        f = g.entities.add_face(pts)
        f.reverse! if f.normal.z < 0
        f.pushpull(h * MM)
      end
      g.set_attribute(DICT, 'leg', 1)
      g.set_attribute(DICT, 'pdim', [plan[:w].to_f, h.to_f, dd.to_f])
      g.set_attribute(DICT, 'ptr', ((DabinFurniture.et * g.transformation).inverse * tr).to_a)      # 이 묶음 기준의 자리 (묶음이 옮겨져도 따라간다)
      g.set_attribute(DICT, 'uid', uid || "#{Time.now.to_f}-#{rand(1_000_000)}")
      g
    end

    # 다리마다의 상판 조각들을 진짜 한 장(한 묶음 · 한 덩어리 면)으로 합친다. 싱크볼·인덕션 구멍은 그대로 뚫는다.
    #   조각들은 서로 직각으로 놓여 있으므로 첫 조각의 방향을 기준으로 모눈을 만들어 합친다. 못 합치면 nil
    def self.merge_tops(ae, set, tops)
      fr = set.transformation * tops.first.transformation            # 기준 좌표 (첫 조각의 자리)
      inv = fr.inverse
      rects = []; holes = []; zs = []
      tops.each do |c|
        tw = inv * set.transformation * c.transformation
        fs = c.entities.grep(Sketchup::Face).select { |f| f.normal.z.abs > 0.99 }
        return nil if fs.empty?
        zz = fs.map { |f| f.vertices.first.position.transform(tw).z.to_f }
        z0 = zz.min; z1 = zz.max
        zs << [z0, z1]
        bot = fs.select { |f| (f.vertices.first.position.transform(tw).z.to_f - z0).abs < 0.01 * MM }.max_by(&:area)
        op = bot.outer_loop.vertices.map { |v| v.position.transform(tw) }
        xs = op.map { |q| q.x.to_f }; ys = op.map { |q| q.y.to_f }
        return nil if op.any? { |q| [xs.min, xs.max].none? { |x| (q.x - x).abs < 0.05 * MM } && [ys.min, ys.max].none? { |y| (q.y - y).abs < 0.05 * MM } }      # 네모가 아니면 (비스듬히 놓였으면) 그만둔다
        rects << [xs.min, xs.max, ys.min, ys.max]
        (bot.loops - [bot.outer_loop]).each { |lp| holes << lp.vertices.map { |v| q = v.position.transform(tw); [q.x.to_f, q.y.to_f] } }
      end
      z0 = zs.first[0]; z1 = zs.first[1]
      return nil if zs.any? { |a, b| (a - z0).abs > 0.05 * MM || (b - z1).abs > 0.05 * MM }      # 높이나 두께가 다른 상판끼리는 합치지 않는다
      uniq = lambda { |vals| vals.sort.each_with_object([]) { |v, acc| acc << v if acc.empty? || (v - acc.last).abs > 0.02 * MM } }
      gx = uniq.call(rects.flat_map { |q| [q[0], q[1]] }); gy = uniq.call(rects.flat_map { |q| [q[2], q[3]] })
      g = ae.add_group
      e = g.entities
      (0...gx.size - 1).each do |i|
        (0...gy.size - 1).each do |j|
          cx = (gx[i] + gx[i + 1]) / 2.0; cy = (gy[j] + gy[j + 1]) / 2.0
          next unless rects.any? { |q| cx > q[0] && cx < q[1] && cy > q[2] && cy < q[3] }
          e.add_face([gx[i], gy[j], z0], [gx[i + 1], gy[j], z0], [gx[i + 1], gy[j + 1], z0], [gx[i], gy[j + 1], z0])
        end
      end
      inner = e.grep(Sketchup::Edge).select { |ed| ed.faces.size == 2 }
      e.erase_entities(inner) unless inner.empty?
      stray = e.grep(Sketchup::Edge).select { |ed| ed.faces.empty? }
      e.erase_entities(stray) unless stray.empty?
      # 한 줄 위에 남은 중간 점 없애기: 면을 지우고 꼭짓점만 추려 다시 그린다
      polys = e.grep(Sketchup::Face).map do |f|
        ps = f.outer_loop.vertices.map(&:position); n = ps.size
        (0...n).reject { |i| a = ps[i - 1]; b = ps[i]; c = ps[(i + 1) % n]; ((b - a) * (c - b)).length.to_f < 1.0e-6 }.map { |i| ps[i] }
      end
      e.clear!
      polys.each { |ps| e.add_face(ps) }
      holes.each do |hp|
        hf = e.add_face(hp.map { |x, y| Geom::Point3d.new(x, y, z0) })
        hf.erase! if hf && hf.valid?
      end
      e.grep(Sketchup::Face).each do |f|
        f.reverse! if f.normal.z < 0
        f.pushpull(z1 - z0)
      end
      e.grep(Sketchup::Edge).each { |ed| ed.soft = ed.smooth = true if (ed.start.position.z - ed.end.position.z).abs > 0.01 && ed.faces.size == 2 && ed.faces[0].normal.angle_between(ed.faces[1].normal) < 0.6 }
      g.transformation = fr
      g
    rescue StandardError => er
      DabinFurniture.log("상판 합치기 오류: #{er.class}: #{er.message} | #{(er.backtrace || []).first(3).join(' | ')}")
      g.erase! if g && g.valid?
      nil
    end

    # 세트 싸기: 코너로 이어진 하부장들과, 거기 붙어 있는 아직 안 만든 다리 박스를 한 덩어리 묶음으로 합친다
    #   안에 다리별 묶음이 남지 않게 풀어 넣고, 다리 기록(만든 다리 · 안 만든 다리)은 세트에 적는다
    def self.wrap_sets(model)
      ae = model.active_entities
      cabs = ae.grep(Sketchup::Group).select { |g| g.valid? && g.get_attribute(DICT, 'kind') == 'lower' && g.get_attribute(DICT, 'dim').is_a?(Array) && g.get_attribute(DICT, 'cfg') }
      return if cabs.empty?
      et = DabinFurniture.et
      link = Hash.new { |hh, k| hh[k] = [] }
      boxes = Hash.new { |hh, k| hh[k] = [] }
      cabs.each do |g|
        dim = g.get_attribute(DICT, 'dim'); tw = et * g.transformation
        plan = { origin: tw.origin, right: tw.xaxis.normalize, out: tw.yaxis.normalize.reverse, w: dim[0].to_f }
        sn = sense(model, plan, dim[1].to_f, dim[2].to_f, [g])
        sn[:nb].each { |nb| next unless cabs.include?(nb); link[g] << nb; link[nb] << g }
        sn[:lg].each { |bx| boxes[g] << bx if bx.valid? && bx.get_attribute(DICT, 'pdim').is_a?(Array) && bx.get_attribute(DICT, 'ptr').is_a?(Array) }
      end
      seen = []
      cabs.each do |g|
        next if seen.include?(g)
        grp = [g]; i = 0
        while i < grp.size
          link[grp[i]].each { |nb| grp << nb unless grp.include?(nb) }
          i += 1
        end
        seen.concat(grp)
        pend = grp.flat_map { |c| boxes[c] }.uniq
        mat0 = grp.first.material
        set = ae.add_group(grp + pend)
        kids = set.entities.grep(Sketchup::Group).select { |c| c.get_attribute(DICT, 'kind') == 'lower' }
        waits = set.entities.grep(Sketchup::Group).select { |c| c.get_attribute(DICT, 'kind').nil? && c.get_attribute(DICT, 'leg') && c.get_attribute(DICT, 'pdim') }
        legs = kids.map do |c|
          { 'dim' => c.get_attribute(DICT, 'dim'), 'cfg' => c.get_attribute(DICT, 'cfg').to_s, 'xa' => c.get_attribute(DICT, 'xa'), 'xb' => c.get_attribute(DICT, 'xb'),
            'uid' => c.get_attribute(DICT, 'uid'), 't' => c.transformation.to_a }
        end
        legs += waits.map do |c|
          { 'dim' => c.get_attribute(DICT, 'pdim'), 'pend' => true, 'uid' => c.get_attribute(DICT, 'uid'), 't' => (c.transformation * Geom::Transformation.new(c.get_attribute(DICT, 'ptr'))).to_a }
        end
        (kids + waits).each(&:explode)
        set.material = mat0 if mat0 && mat0.valid?
        done = legs.reject { |q| q['pend'] }.map { |q| q['dim'][0].to_f.round }
        set.name = "#{legs.size > 1 ? '하부장 세트' : '하부장'} #{done.join(' + ')}#{waits.empty? ? '' : " (안 만든 다리 #{waits.size}개)"}"
        set.set_attribute(DICT, 'kind', 'set')
        set.set_attribute(DICT, 'legs', legs.to_json)
        set.layer = model.layers[DabinFurniture::TAG] || model.layers.add(DabinFurniture::TAG)
        # 상판은 몸통과 다른 객체로: 다리마다의 상판을 세트 밖으로 꺼내 '상판' 한 객체로 묶는다 (이음선은 이미 숨겨져 있어 한 장으로 보인다)
        sid = "#{Time.now.to_f}-#{rand(1_000_000)}"
        set.set_attribute(DICT, 'sid', sid)
        tops = set.entities.grep(Sketchup::Group).select { |c| c.name == '상판' }
        unless tops.empty?
          @topmat ||= {}
          keepm = legs.map { |q| @topmat[q['uid']] }.compact.find(&:valid?)
          topm = keepm || tops.map(&:material).compact.first
          tg = merge_tops(ae, set, tops)             # 진짜 한 장으로 합친다 (묶음 하나, 안에 조각 묶음 없음)
          if tg.nil?                                 # 못 합치는 경우(높이가 다르거나 비스듬함)만 조각들을 한 묶음으로 싼다
            outs = tops.map do |c|
              n = ae.add_instance(c.definition, set.transformation * c.transformation)
              n.name = '상판'; n.material = nil; n.layer = c.layer
              n
            end
            tg = ae.add_group(outs)
          end
          set.entities.erase_entities(tops)
          set.definition.invalidate_bounds if set.definition.respond_to?(:invalidate_bounds)      # 상판을 꺼낸 뒤 묶음 크기를 다시 잰다
          tg.name = "상판 (#{set.name})"
          tg.material = topm if topm
          tg.set_attribute(DICT, 'kind', 'top')
          tg.set_attribute(DICT, 'of', sid)
          tg.layer = set.layer
        end
      end
    rescue StandardError => er
      DabinFurniture.log("세트 싸기 오류: #{er.class}: #{er.message} | #{(er.backtrace || []).first(3).join(' | ')}")
    end

    # 만든 하부장에 적어 둘 설정 (클릭해서 고칠 때 다시 읽는다)
    def self.cfg_of(o)
      { 'mods' => o[:mods].map { |m| { 't' => m[:t], 'w' => m[:w], 'n' => m[:n] || 3, 'dn' => m[:dn] || 0 } },
        'top_t' => o[:top_t], 'kick_h' => o[:kick_h], 'ep_l' => o[:ep_l] ? 1 : 0, 'ep_r' => o[:ep_r] ? 1 : 0, 'back' => o[:back] ? 1 : 0,
        'rnd_l' => DabinFurniture.rounds(o)[0] ? 1 : 0, 'rnd_r' => DabinFurniture.rounds(o)[1] ? 1 : 0, 'rad' => DabinFurniture.rounds(o)[2],
        'cend' => (o[:cend].is_a?(Array) ? o[:cend].map { |v| v ? 1 : 0 } : nil), 'czsame' => (o[:czsame] ? 1 : 0),
        'sink' => o[:sink] ? o[:sink][:id] : 'none', 'faucet' => o[:faucet] || 'none',
        'robo' => !o[:robo_put] ? 'none' : (o[:robo] ? o[:robo][:id] : ''), 'dish' => o[:dish] ? o[:dish][:id] : '', 'nk' => o[:nk] ? 1 : 0, 'nc' => o[:nc] ? 1 : 0, 'handle' => (o[:handle] || 'chan').to_s, 'side' => (%w[sur wf].include?(o[:side].to_s) ? o[:side].to_s : 'ep'), 'cznk' => (o[:cznk] ? 1 : 0), 'czh' => o[:czh].to_s, 'so_l' => (o[:so_l] ? 1 : 0), 'so_r' => (o[:so_r] ? 1 : 0), 'cuse' => (o[:cuse] ? 1 : 0) }
        .merge('gk' => (o[:gk].is_a?(Array) ? o[:gk].map { |v| v ? 1 : 0 } : nil), 'gke' => (o[:gke].is_a?(Array) ? o[:gke] : nil), 'cone' => (o[:cone] ? 1 : 0), 'czep' => (o[:czep].nil? ? nil : (o[:czep] ? 1 : 0)),      # 코너장 · 코너 통 (옆 장이 생겨 이 장을 다시 만들 때도 그대로 나오게 적어 둔다)
               'cookid' => (o[:cook] && o[:cook][:fam] ? o[:cook][:fam][:id].to_s : ''), 'dishid' => (o[:dish] ? o[:dish][:id].to_s : ''))
        .merge(!o[:isl] && o[:rear] && (o[:rear][:seat] == 'back' || o[:rear][:cz].to_s != 'none') ? { 'rear' => { 'seat' => o[:rear][:seat], 'cz' => o[:rear][:cz], 'sd' => o[:rear][:sd], 'rw' => o[:rear][:rw], 'rs' => o[:rear][:rs], 'rnc' => o[:rear][:rnc] ? 1 : 0, 'exp' => o[:rexp], 'eo' => o[:eopen],
                                                                       'rm' => (o[:rear][:rmods] || []).map { |m| { 't' => m[:t], 'w' => m[:w], 'n' => m[:n] || 3, 'dn' => m[:dn] || 0 } } } } : {})
        .merge(o[:isl] ? { 'isl' => { 'seat' => o[:isl][:seat], 'sd' => o[:isl][:sd], 'sw' => o[:isl][:sw], 'bd' => o[:isl][:bd], 'rw' => o[:isl][:rw], 'rs' => o[:isl][:rs], 'nk' => o[:isl][:nk] ? 1 : 0, 'nc' => o[:isl][:nc] ? 1 : 0, 'rnc' => o[:isl][:rnc] ? 1 : 0, 'rm' => (o[:isl][:rmods] || []).map { |m| { 't' => m[:t], 'w' => m[:w], 'n' => m[:n] || 3, 'dn' => m[:dn] || 0 } }, 'side' => o[:isl][:side], 'rk' => o[:isl][:rk].to_f, 'rh' => o[:isl][:rh].to_s }.merge(o[:isl][:step].is_a?(Hash) ? { 'step' => { 'x0' => o[:isl][:step][:x0].to_f, 'x1' => o[:isl][:step][:x1].to_f, 'd1' => o[:isl][:step][:d1].to_f, 'front' => o[:isl][:step][:front] ? 1 : 0 } } : {}) } : {})
    end

    # 만들어 둔 하부장 묶음을 '고칠 박스'로 읽는다. { ents:, plan:, h:, d:, edit: true, cfg: } 또는 nil
    #   설정이 적혀 있지 않은 예전 하부장은 이름(크기 · 칸 종류)에서 읽는다 - 그때는 칸 폭이 자동으로 나온다
    def self.read_made(model, g, host = nil)      # host = 세트 묶음 안에 있을 때 그 세트의 변환 (모델 기준)
      return nil unless g.is_a?(Sketchup::Group) && %w[lower island].include?(g.get_attribute(DICT, 'kind').to_s)
      dim = g.get_attribute(DICT, 'dim')
      cfg = begin
        JSON.parse(g.get_attribute(DICT, 'cfg').to_s)
      rescue StandardError
        nil
      end
      old = false
      unless dim.is_a?(Array) && dim.size == 3 && cfg.is_a?(Hash)
        m = g.name.to_s.match(/하부장 (\d+)×(\d+)×(\d+) · (.+)\z/)
        return nil unless m
        dim = [m[1].to_f, m[2].to_f, m[3].to_f]
        mods = m[4].split(' + ').map { |nm| TYPES.key(nm.strip) }.compact.map { |t| { 't' => t, 'w' => 0, 'n' => 3, 'dn' => 0 } }
        return nil if mods.empty?
        cfg = { 'mods' => mods }
        old = true
      end
      tr = (host || DabinFurniture.et) * g.transformation
      right = tr.xaxis; out = tr.yaxis.reverse
      right = Geom::Vector3d.new(right.x, right.y, 0); out = Geom::Vector3d.new(out.x, out.y, 0)
      return nil if right.length.to_f < 1.0e-9 || out.length.to_f < 1.0e-9
      right.normalize!; out.normalize!
      { ents: [g], plan: { origin: tr.origin, right: right, out: out, w: dim[0].to_f }, h: dim[1].to_f, d: dim[2].to_f, edit: true, old: old, cfg: cfg, uid: g.get_attribute(DICT, 'uid') }
    rescue StandardError => e
      DabinFurniture.log("만든 하부장 읽기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 고칠 하부장의 설정을 설정창 값으로 불러온다 (예전 하부장은 칸 구성만)
    def self.load_cfg(cfg)
      return unless cfg.is_a?(Hash)
      with_scope(cfg['isl'].is_a?(Hash)) do
        Panel.store(cfg.to_json) if cfg.key?('top_t')
        # 끝 라운드: 그 하부장을 만들 때의 값으로 (라운드 기능 전에 만든 하부장은 없음)
        Sketchup.write_default(DICT, 'round_l', cfg['rnd_l'].to_i == 1 ? 1 : 0); Sketchup.write_default(DICT, 'round_r', cfg['rnd_r'].to_i == 1 ? 1 : 0)
        Sketchup.write_default(DICT, 'round_rad', cfg['rad'].to_f) if DabinFurniture::ROUND_RADS.include?(cfg['rad'].to_f)
        Sketchup.write_default(DICT, pk('lower_mods'), cfg['mods'].to_json.tr('"', "'")) if cfg['mods'].is_a?(Array)
      end
    end

    # 고치는 하부장에 딸린 로봇청소기(스테이션과 로봇)는 하부장 묶음 밖에 있으므로 따로 찾는다 - 다시 만들 때 겹치지 않게 지운다
    def self.own_robots(model, plan, dd)
      ents = model.entities.grep(Sketchup::ComponentInstance)
      sts = ents.select do |i|
        next false unless i.valid? && i.get_attribute('DabinAppliance', 'item') == 'robo_station'
        v = i.transformation.origin - plan[:origin]
        x = (v % plan[:right]) / MM; b = (v % plan[:out]) / MM
        x > 0.0 && x < plan[:w] && b > -50.0 && b < dd + 50.0 && v.z.to_f.abs / MM < 30.0
      end
      ids = sts.map { |i| i.respond_to?(:persistent_id) ? i.persistent_id : nil }.compact
      sts + ents.select { |i| i.valid? && i.get_attribute('DabinAppliance', 'item') == 'robo' && ids.include?(i.get_attribute('DabinAppliance', 'home')) }
    rescue StandardError
      []
    end

    # 박스 안에 이미 놓여 있는 식기세척기를 찾는다 (다빈 가전으로 넣은 것). [{xc:, back:, w:, h:, d:, toe:, name:}] 왼쪽부터
    def self.find_dishes(model, plan, dd)
      return [] unless defined?(::DabinAppliance::Dish)
      list = []
      (model.active_entities.grep(Sketchup::ComponentInstance) | model.entities.grep(Sketchup::ComponentInstance)).each do |inst|
        next unless inst.valid? && inst.get_attribute('DabinAppliance', 'item') == 'dish'
        fam = ::DabinAppliance::Dish::LIST.find { |f| ::DabinAppliance::Dish.full_name(f) == inst.definition.name }
        next unless fam
        tr = inst.transformation
        v = tr.origin - plan[:origin]
        xc = (v % plan[:right]) / MM; back = (v % plan[:out]) / MM; z = v.z.to_f / MM
        next if xc < fam[:w] / 2.0 - 5.0 || xc > plan[:w] - fam[:w] / 2.0 + 5.0      # 박스 가로 안에 있어야 한다
        next if back < -50.0 || back > dd || z.abs > 30.0
        next if tr.yaxis.reverse % plan[:out] < 0.95                                  # 앞이 같은 쪽을 봐야 한다
        toe = { 'lg_bi' => 150.0, 'lg_de' => 100.0, 'lg_fs' => 0.0, 'ss_bi' => 106.0, 'ss_ao' => 109.0 }[fam[:id]] || 100.0
        list << { xc: xc, back: back, w: fam[:w], h: fam[:h], d: fam[:d], toe: toe, name: ::DabinAppliance::Dish.full_name(fam), found: true }
      end
      list.sort_by { |q| q[:xc] }
    rescue StandardError => e
      DabinFurniture.log("식기세척기 찾기 오류: #{e.class}: #{e.message}")
      []
    end

    # 놓여 있는 식기세척기 수와 칸 목록의 식기세척기 표시 수를 맞춘다 (안 맞으면 나머지 칸을 빈 자리 폭에 비례해 나눠 넣는다)
    def self.fit(list, found, x0, x1)
      return list if found.empty?
      rest = list.reject { |m| m[:t] == 'dish' }
      edges = [x0] + found.flat_map { |q| [q[:xc] - DISH_W / 2.0, q[:xc] + DISH_W / 2.0] } + [x1]
      widths = (0..found.size).map { |i| [edges[2 * i + 1] - edges[2 * i], 0.0].max }
      # 지금 목록이 그대로 들어가면 손대지 않는다 (구간마다 칸 하나에 250mm 는 있어야 한다)
      groups = [[]]
      list.each { |m| m[:t] == 'dish' ? groups << [] : groups.last << m }
      return list if groups.size == widths.size && groups.each_with_index.all? { |grp, i| grp.empty? || widths[i] >= 250.0 * grp.size }
      caps = widths.map { |sw| (sw / 250.0).floor }
      total = widths.sum
      cnt = widths.each_with_index.map { |sw, i| total > 0 ? [[(rest.size * sw / total).round, caps[i]].min, 0].max : 0 }
      cnt[cnt.index(cnt.max)] -= 1 while cnt.sum > rest.size
      while cnt.sum < rest.size
        i = (0...cnt.size).select { |k| cnt[k] < caps[k] }.max_by { |k| widths[k] / (cnt[k] + 1.0) }
        i ||= widths.index(widths.max)          # 들어갈 데가 없으면 가장 넓은 구간에 (그러면 폭 오류로 알려 준다)
        cnt[i] += 1
      end
      out = []; used = 0
      cnt.each_with_index do |n, i|
        out.concat(rest[used, n] || [])
        used += n
        out << { t: 'dish', w: 0.0 } if i < found.size
      end
      out
    end

    # 한 구간 [sa, sb] 에 칸들을 나눠 넣는다. 오류 글 또는 nil
    # 로봇청소기의 최소 규격: 그 제품이 들어가려면 로청장이 얼마나 커야 하는가 → { w: 통 폭, h: 안 높이, d: 깊이 }
    #   제조사 설치 가이드(space)가 있으면 그 치수, 없으면 제품 크기 + 여유(폭 10 · 높이 20). 걸레받이 공간형(높이 200 까지)은 옆판 없이 통 폭 전체를 쓴다
    def self.robo_need(rf)
      return nil unless rf
      sp = rf[:space] ? rf[:space][0] : nil
      hh = sp ? sp[1].to_f : rf[:sh].to_f + 20.0
      inw = sp ? sp[0].to_f : rf[:sw].to_f + 10.0
      { w: inw + (hh > 200.0 ? 2 * T : 0.0), h: hh, d: (sp ? (sp[2].to_f <= 700.0 ? sp[2].to_f : 0.0) : rf[:sd].to_f) }
    end

    # 로청장(폭 mw · 문 위 끝 zc · 깊이 dd)에 그 로봇청소기가 들어가는가 → 안 들어가면 이유 글, 들어가면 nil
    def self.robo_fit(rf, mw, zc, dd)
      nd = robo_need(rf)
      return nil unless nd
      return "로청장 폭 #{mw.round} < 필요한 폭 #{nd[:w].round}" if mw < nd[:w] - 0.5
      return "하부장 높이가 낮음 (스테이션 자리 #{nd[:h].round} 위에 문을 달 자리가 없음)" if zc - nd[:h] < 60.0
      return "하부장 깊이 #{dd.round} < 필요한 깊이 #{nd[:d].round}" if nd[:d] > 0.0 && dd < nd[:d] - 0.5
      nil
    end

    def self.spread(cells, grp, sa, sb, sink_w = 0.0)   # 싱크볼장 폭은 하부장 분배대로 (싱크볼은 그 폭에 맞춰 고른다)
      return nil if grp.empty?
      fixed = grp.map { |m| m[:t] == 'dish' ? DISH_W : (m[:t] == 'mang' && m[:w] <= 0 ? MANG_W : (m[:t] == 'sink' && m[:w] <= 0 ? sink_w : (m[:t] == 'robo' && m[:w] <= 0 ? 600.0 : m[:w]))) }
      autos = fixed.count { |v| v <= 0 }
      rest = sb - sa - fixed.select { |v| v > 0 }.sum
      aw = autos > 0 ? rest / autos : 0.0
      return spread(cells, grp, sa, sb, 0.0) if sink_w > 0 && grp.any? { |m| m[:t] == 'sink' && m[:w] <= 0 } && ((autos > 0 && aw < 250.0) || (autos.zero? && rest < -1.0))   # 싱크볼장 기본 폭이 안 들어가면 남는 대로
      return "칸이 너무 많거나 고정 폭이 큽니다 (자동 칸 폭이 #{aw.round}mm 가 됩니다)." if autos > 0 && aw < 250.0
      if autos.zero? && rest.abs > 1.0       # 폭을 다 정해 놓았는데 안 맞으면, 마지막 칸(망장 말고)이 남는 길이를 받는다
        k = (0...grp.size).to_a.reverse.find { |i| !%w[mang dish].include?(grp[i][:t]) }
        return "칸 폭의 합이 그 구간 길이와 #{rest.round}mm 차이 납니다. 한 칸은 폭을 비워 두세요." if k.nil? || fixed[k] + rest < 250.0
        fixed[k] += rest
      end
      # 자동 폭인 문 달린 칸(문장·싱크볼장)은 문 짝수대로 나눈다 - 2짝 칸 옆의 1짝 칸이면 2:1 이 되어 문짝 폭이 모두 같아진다
      auto_w = {}
      dk = (0...grp.size).select { |i| fixed[i] <= 0 && %w[door sink].include?(grp[i][:t]) }
      if dk.size > 1
        wt = dk.map { |i| grp[i][:dn].to_i > 0 ? grp[i][:dn].to_i : (aw > 550.0 ? 2 : 1) }
        each = aw * dk.size / wt.sum
        dk.each_with_index { |i, k| auto_w[i] = each * wt[k] } if wt.uniq.size > 1 && each >= 250.0
      end
      a = sa
      grp.each_with_index do |m, i|
        b = a + (fixed[i] > 0 ? fixed[i] : (auto_w[i] || aw))
        cells << { t: m[:t], x0: a, x1: b, n: m[:n], dn: m[:dn] }
        a = b
      end
      nil
    end

    # 계산. 좌표(mm): x 왼→오, d = 벽에서 나온 거리, z 위.
    #   돌려주는 것: { parts: [[이름, 종류, x0,x1,d0,d1,z0,z1]], mods: [{t,x0,x1}], top: 싱크볼 구멍 또는 nil, dishes: [새로 넣을 식기세척기 자리], notes: [글], error: 글 또는 nil }
    #   o[:found] = 박스 안에 이미 놓여 있는 식기세척기들 (있으면 그 자리가 기준이 되고, 새로 넣지 않는다)
    NK = 15.0          # 걸레받이 없는 형태: 문이 바닥 가까이까지 내려오고, 밑에는 안으로 들어간 낮은 받침만 둔다
    BP = 18.0          # 백판 두께 (아일랜드처럼 뒤가 보이는 하부장의 뒤 마감판)

    # 백판 옵션: 박스 깊이 안에서 맨 뒤 18 을 백판으로 쓰고, 나머지 장은 그만큼 앞으로 옮겨 만든다 (상판은 백판 위까지 덮는다)
    # 아일랜드: 하부장 통을 문 쪽에 두고, 뒤는 백판으로 막고, 상판을 전체에 덮는다.
    #   바의자 자리 = 뒤쪽(상판이 뒤로 내밀고 그 밑이 비어 있다) 또는 한쪽 끝(통 없이 상판만 — 식탁처럼 앉는다)
    #   옆 마감 = 상판 내림(상판과 같은 판이 양 끝에서 바닥까지) · EP(문과 같은 마감 18T) · 없음
    def self.calc_isl(o, w, h, dd)
      low = o[:isl].nil?                         # 하부장의 '뒤쪽(거실 쪽) 사용': 코너·EP 는 하부장 방식 그대로, 뒤쪽만 아일랜드처럼 쓴다
      il = low ? o[:rear].merge(side: 'none', nk: o[:nk], nc: o[:nc]) : o[:isl]
      lab = low ? '하부장' : '아일랜드'
      st = il[:side] == 'wf' ? o[:top_t] : (il[:side] == 'ep' ? ET : 0.0)
      swl = !low && il[:seat] == 'l' ? il[:sw] : 0.0; swr = !low && il[:seat] == 'r' ? il[:sw] : 0.0
      xa = st + (swl > 0 ? swl + ET : 0.0); xb = w - st - (swr > 0 ? swr + ET : 0.0)
      # 뒤쪽 사용: 깊이 dep 만큼을 뒤쪽에 쓴다. 그 가운데 의자 자리 폭(rw)은 비우고, 나머지는 거실 쪽으로 문이 달린 얕은 장으로 채운다
      #   rw 가 전체면 전부 의자 자리, 0 이면 전부 수납. ('door' = 예전에 저장된 '뒤쪽에도 문' → 전부 수납)
      # 단이 진 아일랜드(step): 깊은 쪽의 더 나온 부분 = 뒤쪽. 깊이는 박스 그대로(깊은 깊이 - 얕은 깊이), 가로는 깊은 쪽 범위만.
      #   뒤쪽을 무엇으로 쓸지 안 골랐으면(없음·끝 자리) 깊이가 280 이상이면 수납, 얕으면 의자 자리
      stp = !low && il[:step].is_a?(Hash) ? il[:step] : nil
      seat = il[:seat]; rwset = il[:rw]
      sf = stp && stp[:front] ? true : false        # 앞(누른 면)이 더 나온 부분 쪽인가 — 그러면 앞 장은 그 폭만, 뒤쪽은 곧은 쪽 전체
      if stp
        sdep = sf ? stp[:d1].to_f - BP : dd - stp[:d1].to_f
        if sf
          xa += stp[:x0].to_f; xb -= w - stp[:x1].to_f
        end
        unless %w[back door].include?(seat)
          seat = sdep >= 280.0 ? 'door' : 'back'; rwset = nil
        end
      end
      rear = %w[back door].include?(seat)
      dep = rear ? (seat == 'door' ? (il[:bd] || 300.0) : il[:sd]) : 0.0
      dep = sdep if stp
      off = rear ? dep + BP : BP
      sdp = rear ? dep : 0.0
      if xb - xa < 300.0
        return { parts: [], mods: [], notes: [], error: '바의자 자리를 빼면 통이 들어갈 가로가 300 보다 좁습니다. 자리 폭을 줄여 주세요.', dishes: [], shown: [], holes: [], sink: nil, cooks: [], robos: [] }
      end
      o = o.merge(kick_h: NK) if il[:nk]
      o = o.merge(nochan: true) if il[:nc]
      # (끝 라운드는 뒤쪽 사용·아일랜드에는 넣지 않는다 — 거실 쪽에서도 끝이 보여서 앞뒤 모서리를 함께 정해야 한다)
      o2 = o.merge(bp: off, rnd_l: false, rnd_r: false, found: (o[:found] || []).map { |q| q.merge(xc: q[:xc] - xa, back: q[:back] - off) })
      o2 = o2.merge(cl: nil, cr: nil, ep_l: false, ep_r: false) unless low
      out = calc0(o2, xb - xa, h, dd - off)
      if out[:error]
        out[:error] = '뒤쪽을 빼면 통 깊이가 너무 얕습니다. 뒤쪽 깊이를 줄이거나 박스를 더 깊게 해 주세요.' if out[:error].include?('낮거나 얕') && sdp > 0
        return out
      end
      zt = h - o[:top_t]; df = dd - OVER
      span = low ? (out[:span] || [0.0, w]) : [0.0, w]      # 상판이 가는 범위 (하부장은 코너에 따라 다르다)
      tj = out[:tjoin]
      out[:parts].each { |q| q[2] += xa; q[3] += xa; q[4] += off; q[5] += off }
      shift_hw(out, xa, off)                    # 경첩 · 팁온 · 서랍 레일 자리도 부재와 함께 옮긴다 (안 옮기면 철물만 제자리에 남아 문과 어긋난다)
      out[:parts].reject! { |q| q[1] == :top }
      out[:parts].each { |q| q[4] = 0.0 if q[1] == :ep } if low      # 하부장 EP 는 뒤쪽 끝까지 (뒤쪽 자리·수납의 옆을 막는다)
      out[:mods].each { |q| q[:x0] += xa; q[:x1] += xa }
      out[:shown].each { |q| q[:x0] += xa; q[:x1] += xa; q[:xc] += xa; q[:back] += off }
      out[:dishes].each { |q| q[:xc] += xa; q[:back] += off }
      out[:holes] = out[:holes].map { |poly| poly.map { |x, d| [x + xa, d + off] } }
      if out[:sink] then out[:sink][:cx] += xa; out[:sink][:dcen] += off end
      out[:cooks].each { |q| q[:xc] += xa; q[:dcen] += off }
      out[:robos].each { |q| q[:xc] += xa }
      out[:kd1] += off if out[:kd1]
      pt = out[:parts]
      # 하부장 코너의 죽는 자리(멍장)를 거실 쪽에서 쓴다: 그 자리의 막힌 통을 빼고, 뒤(거실 쪽)로 문이 달린 깊은 장을 넣는다 (문장 · 로봇청소기장)
      cza = czb = nil; czs = []; cz_note = nil
      if low && %w[door robo].include?(il[:cz].to_s) && !out[:mods].empty?
        depc = dd - 80.0                          # 코너 장 깊이: 앞쪽의 걸레받이·목찬넬 줄에 닿지 않게
        # (도안) 코너장이 주방 장들과 나란히 바깥을 보고 선다: 걸레받이 높이와 목찬넬을 옆 장들과 똑같이 맞춘다
        ro3 = o.merge(handle: (o[:czh].to_s.empty? ? o[:handle] : o[:czh]), kick_h: (o[:czsame] && !o[:cznk] ? o[:kick_h] : NK), nochan: (o[:czsame] ? (o[:czh] ? %w[knob pull push].include?(o[:czh].to_s) : (o[:nochan] || o[:nc] ? true : false)) : (il[:rnc] ? true : false)), cl: nil, cr: nil, ep_l: false, ep_r: false, found: [], sink: nil, cook: nil, dish: nil, rback: true, mods: [{ t: il[:cz].to_s, w: 0.0, n: 3, dn: 0 }])
        [[o[:cl], '왼쪽', 0.0, out[:mods].first[:x0]], [o[:cr], '오른쪽', out[:mods].last[:x1], w]].each do |c, side, c0, c1|
          next unless c && c[:t] == :blind
          ex = o[:rexp]
          if ex.is_a?(Array) && ex.size == 2 && (ex[0].to_f > c0 + 60.0 || ex[1].to_f < c1 - 60.0)
            cz_note = "#{side} 코너의 뒤가 벽에 막혀 있어 코너 장을 넣지 않았습니다."
            next
          end
          # 코너 장의 바깥 끝(이 다리의 끝)이 벽에 닿지 않고 트여 있으면 EP 로 마감한다
          eo = o[:eopen].is_a?(Array) ? o[:eopen][side == '왼쪽' ? 0 : 1] : true
          eo = o[:czep] unless o[:czep].nil?     # 단계 화면에서 정한 대로 (③ 양쪽 마감이 EP · 서라운딩이면 벽에 닿는 끝에도 세운다)
          e0 = c0; e1 = c1
          if eo
            side == '왼쪽' ? (c0 += ET) : (c1 -= ET)
          end
          i0 = c0; i1 = c1                         # (도안) 코너장 안쪽 끝(옆 장과 만나는 쪽)에도 EP 한 장을 바닥까지 세운다 — 코너장 통이 그만큼 줄고, 걸레받이·문 옆이 막힌다
          if o[:czsame]
            side == '왼쪽' ? (c1 -= ET) : (c0 += ET)
          end
          rc = calc0(ro3, c1 - c0, h, depc)
          if rc[:error]
            cz_note = "#{side} 코너 장을 넣지 못했습니다 (#{rc[:error]})"
            next
          end
          pt.reject! { |q| q[0].to_s.start_with?("멍장(#{side})") }
          cov = o[:czsame] ? OVER : 0.0            # (도안) 코너장 문 면을 그 옆 백판 면(박스 끝)과 한 면으로 맞춘다 — 문만 5 들어가 턱이 지지 않게
          pt << ["코너 EP(#{side})", :ep, (side == '왼쪽' ? e0 : e1 - ET), (side == '왼쪽' ? e0 + ET : e1), OVER - cov, dd, 0.0, zt, :rear] if eo
          rc[:parts].each { |q| pt << ["코너 #{q[0]}", q[1], c1 - q[3], c1 - q[2], depc - q[5] - cov, depc - q[4] - cov, q[6], q[7], :rear] unless q[1] == :top }
          pt << ["코너 안쪽 EP(#{side})", :ep, (side == '왼쪽' ? c1 : i0), (side == '왼쪽' ? i1 : c0), OVER - cov, depc - cov, 0.0, zt, :rear] if o[:czsame]
          # 코너장 문의 경첩: 통이 반 바퀴 돌아 거실 쪽을 보므로 경첩 자리도 같이 돌린다 (rear = 뒤를 보는 문)
          (rc[:pushes] || []).each do |hq|
            (out[:pushes] ||= []) << hq.merge(x: c1 - hq[:x], d: depc - hq[:d] - cov, bk: depc - hq[:bk] - cov, door: "코너 #{hq[:door]}", rear: true)
          end
          # 코너장을 로청장으로 고르면 로봇청소기도 그 안에 넣는다 (거실 쪽을 보게 반 바퀴 돌려서)
          (rc[:robos] || []).each { |rq| out[:robos] << { xc: c1 - rq[:xc], rear: true } }
          (rc[:hinges] || []).each do |hq|
            (out[:hinges] ||= []) << hq.merge(x: c1 - hq[:x], sg: -hq[:sg], d: depc - hq[:d] - cov, px: c1 - hq[:px], py: depc - hq[:py] - cov, door: "코너 #{hq[:door]}", rear: true)
          end
          c0 = i0; c1 = i1
          czs << [e0, e1]
          side == '왼쪽' ? (cza = c1) : (czb = c0)
        end
      end
      # 뒤쪽을 쓸 수 있는 가로 범위: 아일랜드 = 통 전체 · 하부장 = 상판 범위 가운데 뒤가 벽에 막히지 않은 곳 (EP 안쪽)
      ra = low ? span[0] : xa; rb = low ? span[1] : xb
      nl = stp && !sf && stp[:x0].to_f > 1.0; nr = stp && !sf && stp[:x1].to_f < w - 1.0      # (앞이 곧은 쪽) 얕은 쪽(뒤가 비는 쪽)이 왼쪽 / 오른쪽
      bl = sf && stp[:x0].to_f > 1.0; br = sf && stp[:x1].to_f < w - 1.0                        # (앞이 나온 쪽) 앞 장이 없는 쪽(뒤쪽만 있는 쪽)이 왼쪽 / 오른쪽
      if stp && !sf
        ra = [ra, stp[:x0].to_f + (nl ? ET : 0.0)].max; rb = [rb, stp[:x1].to_f - (nr ? ET : 0.0)].min
      elsif sf
        ra = ET if bl; rb = w - ET if br          # 뒤쪽은 곧은 쪽 전체 (앞 장보다 더 나간 끝은 마감판 한 장)
      end
      if low
        if o[:rexp].is_a?(Array) && o[:rexp].size == 2
          ra = [ra, o[:rexp][0].to_f].max; rb = [rb, o[:rexp][1].to_f].min
        end
        ra = [ra, ET].max if o[:ep_l] && o[:cl].nil?
        rb = [rb, w - ET].min if o[:ep_r] && o[:cr].nil?
        ra = [ra, cza + (sdp > 0 && !o[:czsame] ? ET : 0.0)].max if cza     # 코너 장 자리는 빼고 (자리와 만나는 끝에는 마감판 한 장)
        rb = [rb, czb - (sdp > 0 && !o[:czsame] ? ET : 0.0)].min if czb
      end
      full = [rb - ra, 0.0].max
      rw = !rear ? 0.0 : (seat == 'door' ? 0.0 : ((rwset.nil? || rwset.to_f < 0) ? full : [rwset.to_f, full].min))
      rw = full if rear && full - rw < 300.0 + ET             # 남는 폭이 장 하나(300)도 안 되면 전부 의자 자리
      gw = rear ? full - rw - (rw > 0 ? ET : 0.0) : 0.0       # 뒤 장 폭 (자리 쪽 끝에는 마감판 한 장)
      gw = 0.0 if gw < 300.0
      pa = low ? span[0] + (o[:ep_l] && o[:cl].nil? ? ET : 0.0) : xa; pb = low ? span[1] - (o[:ep_r] && o[:cr].nil? ? ET : 0.0) : xb      # (EP 가 뒤쪽 끝까지 가므로 백판은 EP 사이)
      pa = [pa, cza].max if cza; pb = [pb, czb].min if czb
      pa = 0.0 if bl; pb = w if br                 # 앞 장이 없는 쪽: 뒤 장의 등(주방 쪽에서 보이는 면)도 백판으로 막는다
      pt << ['코너 장 마감판(왼쪽)', :ep, cza, cza + ET, OVER, sdp, 0.0, zt, :rear] if cza && sdp > OVER + 1.0 && !o[:czsame]      # (코너 안쪽 EP 가 이미 있으면 한 장 더 세우지 않는다)
      pt << ['코너 장 마감판(오른쪽)', :ep, czb - ET, czb, OVER, sdp, 0.0, zt, :rear] if czb && sdp > OVER + 1.0 && !o[:czsame]
      pt << ['백판', :backp, pa, pb, sdp, sdp + BP, 0.0, zt]        # 앞 장의 뒤는 언제나 백판으로 막는다 (의자 자리에서 보이는 면)
      # 단이 지는 자리: 더 나온 부분의 옆(얕은 쪽에서 보이는 면)을 마감판 한 장으로 막는다 (의자 자리면 상판을 받치는 다리가 된다)
      pt << ['끝 마감판', :ep, 0.0, ET, 0.0, sdp, 0.0, zt, :rear] if bl && sdp > 1.0
      pt << ['끝 마감판', :ep, w - ET, w, 0.0, sdp, 0.0, zt, :rear] if br && sdp > 1.0
      pt << ['단 마감판', :ep, stp[:x0].to_f, stp[:x0].to_f + ET, 0.0, sdp, 0.0, zt, :rear] if nl && sdp > 1.0
      pt << ['단 마감판', :ep, stp[:x1].to_f - ET, stp[:x1].to_f, 0.0, sdp, 0.0, zt, :rear] if nr && sdp > 1.0
      rear_n = 0; s0 = s1 = g0 = g1 = nil
      if rear && full > 0
        # 자리 위치: 거실 쪽에서 봤을 때 왼쪽('l') = 모델에서는 오른쪽 끝
        if rw > 0
          il[:rs] == 'r' ? (s0 = ra; s1 = ra + rw) : (s0 = rb - rw; s1 = rb)
        end
        if gw > 0
          if rw <= 0 then g0 = ra; g1 = rb
          elsif il[:rs] == 'r' then g0 = s1 + ET; g1 = rb
          else g0 = ra; g1 = s0 - ET
          end
          if dep < 280.0
            out[:error] = '뒤쪽에 장을 넣으려면 뒤쪽 깊이가 280 이상이어야 합니다. 깊이를 늘리거나 의자 자리 폭을 전체로 해 주세요.'
            return out
          end
          rml = (il[:rmods] || []).empty? ? auto_mods(g1 - g0) : il[:rmods]
          ro2 = o.merge(kick_h: (il[:rk].to_f > 0.0 ? il[:rk].to_f : NK), nochan: (il[:rnc] ? true : false), cl: nil, cr: nil, ep_l: false, ep_r: false, found: [], sink: nil, cook: nil, dish: nil, rback: true)      # 거실 쪽은 걸레받이 없이
          ro2 = ro2.merge(handle: il[:rh].to_s, bevel: false) if %w[push chan knob pull].include?(il[:rh].to_s)      # (아일랜드 단계 화면에서 거실 쪽 손잡이를 따로 골랐을 때만)
          rr = calc0(ro2.merge(mods: rml), g1 - g0, h, dep)
          if rr[:error] && !(il[:rmods] || []).empty?      # 골라 둔 칸이 줄어든 폭에 안 들어가면 문장으로 다시 자동 배치
            rml = auto_mods(g1 - g0)
            rr = calc0(ro2.merge(mods: rml), g1 - g0, h, dep)
          end
          if rr[:error]
            out[:error] = "뒤쪽(거실 쪽) 장: #{rr[:error]}"
            return out
          end
          # 뒤에서 봤을 때 칸 순서가 목록 순서(왼쪽부터)와 같게, 좌우를 뒤집어 놓는다
          rr[:parts].each { |q| pt << ["뒤 #{q[0]}", q[1], g1 - q[3], g1 - q[2], dep - q[5], dep - q[4], q[6], q[7], :rear] unless q[1] == :top }
          unless low                               # 아일랜드: 거실 쪽 수납장의 문도 열리게 경첩 · 푸시(팁온) 자리를 같이 돌려 넣는다 (코너장과 같은 방식)
            (rr[:pushes] || []).each do |hq|
              (out[:pushes] ||= []) << hq.merge(x: g1 - hq[:x], d: dep - hq[:d], bk: dep - hq[:bk], door: "뒤 #{hq[:door]}", rear: true)
            end
            (rr[:hinges] || []).each do |hq|
              (out[:hinges] ||= []) << hq.merge(x: g1 - hq[:x], sg: -hq[:sg], d: dep - hq[:d], px: (hq[:px] ? g1 - hq[:px] : nil), py: (hq[:py] ? dep - hq[:py] : nil), door: "뒤 #{hq[:door]}", rear: true)
            end
          end
          ro = w - g1                              # 설정창의 '거실 쪽에서 본 그림'용: 뒤에서 본 가로 자리
          out[:rear] = { cells: rr[:mods].map { |q| q.merge(x0: q[:x0] + ro, x1: q[:x1] + ro) }, mods: rml }
          rear_n = rr[:parts].count { |q| q[1] == :door }
          # 뒤 장이 의자 자리와 만나는 끝: 앉는 쪽에서 보이므로 마감판으로 막는다
          if rw > 0
            e0 = il[:rs] == 'r' ? s1 : s0 - ET
            pt << ['뒤 장 마감판', :ep, e0, e0 + ET, OVER, dep, 0.0, zt, :rear]
          end
        end
      end
      # 끝 자리 쪽 통 옆: 앉는 쪽에서 보이므로 마감판으로 막는다
      pt << ['자리 쪽 마감판(왼쪽)', :ep, xa - ET, xa, (nl ? sdp : 0.0), df, 0.0, zt] if swl > 0
      pt << ['자리 쪽 마감판(오른쪽)', :ep, xb, xb + ET, (nr ? sdp : 0.0), df, 0.0, zt] if swr > 0
      if st > 0
        lx = sf ? stp[:x0].to_f : 0.0; rx = sf ? stp[:x1].to_f : w          # 옆 마감은 앞 장의 양 끝에 선다
        [[lx, lx + st, '왼쪽', swl, (nl ? sdp : (bl ? off : nil))], [rx - st, rx, '오른쪽', swr, (nr ? sdp : (br ? off : nil))]].each do |e0, e1, side, sw, shal|      # shal = 그쪽 끝은 뒤가 비었거나(얕은 쪽) 뒤쪽이 더 나가 있어서, 옆 마감이 이 깊이에서 시작한다
          if il[:side] == 'wf' then pt << ["상판 내림(#{side})", :wfall, e0, e1, (shal || 0.0), dd, 0.0, zt]
          else pt << ["EP(#{side})", :ep, e0, e1, (shal || (sw > 0 ? 0.0 : (g0 ? OVER : sdp))), (sw > 0 ? dd : df), 0.0, zt]      # 끝 자리 쪽 EP 는 상판을 받치는 다리라 깊이 전체
          end
        end
      end
      pt << ['상판', :top, span[0], span[1], 0.0, dd, zt, h]
      # 상판에서 빠지는 네모: 앞이 곧은 쪽이면 얕은 쪽의 뒤, 앞이 나온 쪽이면 앞 장이 없는 쪽의 앞
      out[:tnotch] = if (nl || nr) && sdp > 1.0 then { x0: (nl ? 0.0 : stp[:x1].to_f), x1: (nl ? stp[:x0].to_f : w), da: 0.0, db: sdp }
                     elsif bl || br then { x0: (bl ? 0.0 : stp[:x1].to_f), x1: (bl ? stp[:x0].to_f : w), da: off, db: dd }
                     end
      # 설정창의 '거실 쪽에서 본 그림': 뒤에서 보이는 것 전부 (백판 → 옆 마감 · 상판 → 뒤 장), 좌우를 뒤집어서
      rv = lambda { |q| [q[1].to_s, w - q[3], w - q[2]] + q[4, 4] }
      out[:rview] = pt.select { |q| q[1] == :backp }.map(&rv) + pt.select { |q| q[8] != :rear && %i[ep wfall top].include?(q[1]) }.map(&rv) + pt.select { |q| q[8] == :rear }.map(&rv)
      out[:span] = span
      out[:tjoin] = low ? tj : nil
      out[:isl] = { xa: (low ? span[0] : xa), xb: (low ? span[1] : xb), sdp: sdp, swl: swl, swr: swr, st: st, rn: rear_n, s0: s0, s1: s1, g0: g0, g1: g1, rw: rw, full: full, ra: ra, rb: rb, cz: czs, step: (stp ? { x0: stp[:x0].to_f, x1: stp[:x1].to_f, front: sf } : nil), notch: out[:tnotch], sx0: (sf ? stp[:x0].to_f : 0.0), sx1: (sf ? stp[:x1].to_f : w), sy0: (nl ? sdp : (bl ? off : 0.0)), sy1: (nr ? sdp : (br ? off : 0.0)) }
      nt = ["#{lab}: 앞 장 깊이 #{(dd - off).round} · 뒤는 백판 #{BP.round}T 로 막습니다."]
      nt << "단이 진 박스: 앞 장은 얕은 깊이 #{stp[:d1].to_f.round} 로 끝까지 가고, 더 나온 부분(가로 #{(stp[:x1].to_f - stp[:x0].to_f).round} · 깊이 #{sdp.round})을 뒤쪽으로 씁니다. 상판은 박스 모양 그대로 한 장입니다." if stp && !sf
      nt << "단이 진 박스: 앞 장은 누른 면의 폭 #{(stp[:x1].to_f - stp[:x0].to_f).round} 만큼만 서고, 곧은 쪽(가로 #{w.round} · 깊이 #{stp[:d1].to_f.round})을 전부 뒤쪽으로 씁니다. 상판은 박스 모양 그대로 한 장입니다." if sf
      nt << "뒤쪽을 쓸 수 있는 곳(벽에 막히지 않은 곳)은 가로 #{full.round} 입니다." if low && rear && full < span[1] - span[0] - 2 * ET - 1.0
      nt << '뒤쪽이 전부 벽에 막혀 있어 뒤쪽 자리·수납을 만들지 않았습니다.' if low && rear && full <= 0
      czs.each { |c0, c1| nt << "코너(멍장) 자리 #{(c1 - c0).round} 를 거실 쪽에서 씁니다: #{il[:cz].to_s == 'robo' ? (o[:robo] && o[:robo_put] ? '로봇청소기장' : '로봇청소기장 (자리만)') : '문장'} · 깊이 #{(dd - 80.0).round}." }
      nt << cz_note if cz_note
      nt << '코너(멍장) 거실 쪽: 죽는 자리는 옆 다리 끝에 있습니다. 여기서 골라 둔 대로 옆 다리를 만들 때 들어갑니다.' if low && %w[door robo].include?(il[:cz].to_s) && czs.empty? && cz_note.nil?
      nt << "뒤쪽 의자 자리: 폭 #{rw.round} · 상판이 #{sdp.round} 내밀고 그 밑이 비어 있습니다#{sdp < 250.0 ? ' (무릎이 들어가려면 250 이상이 좋습니다)' : ''}." if rw > 0
      nt << "뒤쪽 수납: 폭 #{(g1 - g0).round} · 깊이 #{sdp.round} · 문·서랍 앞판 #{rear_n}장 (2번 칸의 [뒤쪽] 그림을 누르면 칸을 고릅니다). 걸레받이 없이 내려옵니다." if g0
      nt << "바의자 자리(#{swl > 0 ? '왼쪽' : '오른쪽'} 끝): 폭 #{(swl + swr).round} 은 통 없이 상판만 갑니다." if swl + swr > 0
      nt << '끝 자리 쪽에 상판을 받칠 옆 마감이 없습니다. 옆 마감을 상판 내림이나 EP 로 해 주세요.' if swl + swr > 0 && st <= 0
      nt << "상판 윗면 높이 #{h.round}: 바의자에 앉으려면 보통 900 안팎, 일반 의자는 720~750 입니다." if (rw > 0 || swl + swr > 0) && h > 1000.0
      nt << '걸레받이 없음: 문이 바닥 가까이까지 내려옵니다 (밑에 15 높이 받침만 안으로 들어가 있습니다).' if il[:nk] && !low
      nt << "목찬넬 없음(#{[il[:nc] ? '주방 쪽' : nil, (g0 && il[:rnc]) ? '거실 쪽' : nil].compact.join(' · ')}): 문·서랍이 상판 밑까지 올라갑니다 (푸시 도어나 손잡이로 엽니다)." if il[:nc] || (g0 && il[:rnc])
      out[:notes] = nt + out[:notes]
      out
    end

    # 통을 옆(dx) · 앞뒤(dd2)로 옮길 때 그 통에 달리는 철물의 자리도 같이 옮긴다. bk = 통 뒤가 벽에서 떨어진 만큼 (레일 길이를 정할 때 뺀다)
    def self.shift_hw(out, dx, dd2)
      (out[:hinges] || []).each { |q| q[:x] += dx; q[:px] += dx; q[:mx] += dx if q[:mx]; q[:d] += dd2; q[:py] += dd2 }
      (out[:pushes] || []).each { |q| q[:x] += dx; q[:d] += dd2; q[:bk] += dd2 }
      (out[:drawers] || []).each { |q| q[:a] += dx; q[:b] += dx; q[:bk] = q[:bk].to_f + dd2 }
      (out[:mangs] || []).each { |q| q[:a] += dx; q[:b] += dx; q[:bk] = q[:bk].to_f + dd2 }
      (out[:slides] || []).each { |q| next unless q[:rail]; q[:rail][:a] += dx; q[:rail][:b] += dx; q[:rail][:bk] = q[:rail][:bk].to_f + dd2 }
    end

    def self.calc(o, w, h, dd)
      return calc_isl(o, w, h, dd) if o[:isl]
      o = o.merge(kick_h: NK) if o[:nk]            # 하부장도: 걸레받이 없음 · 목찬넬 없음
      o = o.merge(nochan: true) if o[:nc]
      o = o.merge(nochan: true) if %w[knob pull push].include?(o[:handle].to_s)          # 꼭지 · ㄷ자 손잡이: 목찬넬 없이 문이 상판 밑까지 올라가고 문 · 서랍에 손잡이를 단다
      o = o.merge(bevel: true) if o[:handle].to_s == 'bevel' && !o[:nochan]         # 빗각도어: 문 위 틈 30 은 그대로 · 목찬넬 대신 틈 뒤를 서라운딩(통 앞에 붙는 판)으로 막고 문 윗날을 안쪽으로 깎는다
      if o[:rear] && o[:rear][:seat] == 'back'      # 다른 장에서 켜 둔 '뒤쪽 사용'이 이 장에는 안 맞을 때(깊이가 얕음): 오류 대신 뒤쪽 사용을 빼고 만든다
        r0 = calc_isl(o, w, h, dd)
        return r0 unless r0[:error].to_s.include?('통 깊이가 너무 얕습니다')
        r1 = calc(o.merge(rear: o[:rear].merge(seat: 'none')), w, h, dd)
        return r0 if r1[:error]
        r1[:notes] << "이 장은 깊이(#{dd.round})가 얕아서 뒤쪽을 쓰지 않고(뒤 막음) 만듭니다. 뒤쪽을 쓰려면 뒤쪽 깊이를 줄여 주세요."
        return r1
      end
      return calc_isl(o, w, h, dd) if o[:rear] && (o[:rear][:seat] == 'back' ||      # 하부장: 뒤쪽(거실 쪽) 사용 · 코너(멍장) 거실 쪽 수납
                                                   (%w[door robo].include?(o[:rear][:cz].to_s) && [o[:cl], o[:cr]].any? { |c| c && c[:t] == :blind }))
      return calc0(o, w, h, dd) unless o[:back]
      o2 = o.merge(bp: BP, found: (o[:found] || []).map { |q| q.merge(back: q[:back] - BP) })
      out = calc0(o2, w, h, dd - BP)
      return out if out[:error]
      out[:parts].each { |q| q[4] += BP; q[5] += BP }
      shift_hw(out, 0.0, BP)
      out[:parts].each { |q| q[4] = 0.0 if q[1] == :top }
      zt = h - o[:top_t]
      bpa = 0.0; bpb = w
      if o[:cend].is_a?(Array)                 # (도안) 트인 멍장 끝의 코너 EP 는 맨 뒤까지 가고, 백판은 그 사이에 선다 (끝에서 백판 마구리가 보이지 않게)
        out[:parts].each do |q|
          next unless (q[0].to_s.start_with?('코너 EP(') || q[0].to_s =~ /\AEP\((왼쪽|오른쪽)\)\z/) && q[8].nil?      # 끝 EP 도 맨 뒤까지 (백판 마구리가 끝에서 보이지 않게 · 옆의 판과 한 장으로 이어지게)
          q[4] = 0.0
          q[0].include?('왼쪽') ? (bpa = ET) : (bpb = w - ET)
        end
      end
      out[:parts] << ['백판', :backp, bpa, bpb, 0.0, BP, 0.0, zt]
      (out[:dishes] + out[:shown]).each { |q| q[:back] += BP }
      out[:holes] = out[:holes].map { |poly| poly.map { |x, d| [x, d + BP] } }
      out[:sink][:dcen] += BP if out[:sink]
      out[:cooks].each { |q| q[:dcen] += BP }
      out[:kd1] += BP if out[:kd1]
      out[:notes] << "백판 #{BP.round}T: 뒤쪽 전체(폭 #{w.round} · 바닥부터 상판 밑까지)를 문과 같은 마감으로 막았습니다. 통 깊이는 그만큼 줄고, 상판은 백판 위까지 덮습니다."
      out
    end

    def self.calc0(o, w, h, dd)
      out = { parts: [], mods: [], notes: [], error: nil, dishes: [], shown: [], holes: [], sink: nil, cooks: [], robos: [] }
      pt = out[:parts]
      zt = h - o[:top_t]                       # 상판 밑
      ch = o[:nochan] ? GAP : CH               # 목찬넬 없음(아일랜드 옵션): 문이 상판 밑까지 올라가고 서랍 사이도 문 틈만 둔다
      cr0 = o[:nochan] || o[:bevel] ? 0.0 : CR
      kh = o[:kick_h]
      df = dd - OVER                           # 문 앞면
      dc = df - DT - BUMP                      # 통 깊이
      zc = zt - ch                             # 목찬넬 아래 끝 = 문 위 끝
      cd = dc - cr0                             # 목찬넬 면
      # 코너 (sense 가 찾는다): { t: :butt, x: } = 옆 하부장이 이 끝을 막고 있다 (그 장 앞에서 시작) · { t: :blind, bw: } = 옆 하부장이 이 장 앞 끝에 붙어 있다 (그만큼은 가려지는 멍장)
      #   코너 쪽에는 EP 가 없다. 문은 옆 장 문 면에서 휠라만큼 띄워 시작한다. 상판은 butt 면 옆 장 상판 앞에서, blind 면 벽 끝까지 간다.
      cl = o[:cl]; cr = o[:cr]
      epl = o[:ep_l] && cl.nil?; epr = o[:ep_r] && cr.nil?
      # 끝 라운드 (모든 가구 공통 설정): EP 가 있는 끝은 EP 자리에 폭 = 반지름인 둥근 기둥이 서고, 상판도 그 선을 따라 모서리가 둥글다
      rndl, rndr, rad = DabinFurniture.rounds(o)
      rndl &&= epl; rndr &&= epr
      sur = o[:side].to_s == 'sur'               # 양쪽 마감 = 서라운딩 (상부장과 같다): 끝에 EP 대신 문 면에 폭 60 짜리 테가 서고, 통은 그 안쪽에서 시작한다
      wfl = o[:side].to_s == 'wf'                # 양쪽 마감 = 상판 내림: 끝에 EP 대신 상판과 같은 판(두께 = 상판 두께)이 바닥까지 내려온다
      rndl = rndr = false if sur || wfl
      ewl = sur ? 60.0 : (wfl ? o[:top_t].to_f : (rndl ? rad : ET)); ewr = sur ? 60.0 : (wfl ? o[:top_t].to_f : (rndr ? rad : ET))
      x0 = epl ? ewl : 0.0
      x1 = w - (epr ? ewr : 0.0)
      ta = 0.0; tb = w                         # 상판이 가는 범위
      fla = nil; frb = nil                       # 옆 장 문 면 (휠라가 시작하는 자리)
      if cl
        ta = [cl[:x].to_f, 0.0].max if cl[:t] == :butt
        fla = (cl[:t] == :butt ? cl[:x].to_f : cl[:bw].to_f) - OVER
        x0 = fla + FIL
      end
      if cr
        tb = w - [cr[:x].to_f, 0.0].max if cr[:t] == :butt
        frb = w - (cr[:t] == :butt ? cr[:x].to_f : cr[:bw].to_f) + OVER
        x1 = frb - FIL
      end
      out[:span] = [ta, tb]
      # 코너에서 걸레받이·목찬넬이 ㄱ자로 딱 만나게: 옆 장의 그 면(문 면에서 들어간 자리)까지 가고, 앞에서 시작하는 쪽(butt)이 두께만큼 더 들어가 맞댄다
      cin = lambda { |c, rec| rec + (c[:t] == :butt ? T : 0.0) }
      found = o[:found] || []
      list = o[:mods]
      cells = []
      if (cl || cr) && x1 - x0 < 250.0 then out[:error] = '코너를 빼면 남는 가로가 250 보다 좁습니다.'
      elsif list.empty? then out[:error] = "칸이 없습니다. 위의 '칸 넣기'에서 넣을 칸을 눌러 주세요."
      elsif zt - kh < 300.0 || dc < 200.0 then out[:error] = '박스가 너무 낮거나 얕습니다 (높이·깊이를 확인해 주세요).'      # 통 깊이 200 부터 (도안의 얕은 문장: 구역 깊이 250 → 통 230)
      elsif found.empty? then out[:error] = spread(cells, list, x0, x1)
      else
        groups = [[]]
        list.each { |m| m[:t] == 'dish' ? groups << [] : groups.last << m }
        edges = [x0] + found.flat_map { |q| [q[:xc] - DISH_W / 2.0, q[:xc] + DISH_W / 2.0] } + [x1]
        groups.each_with_index do |grp, gi|
          sa = edges[2 * gi]; sb = edges[2 * gi + 1]
          if sb - sa < -1.0 then out[:error] = '식기세척기가 박스 끝이나 다른 식기세척기와 겹칩니다.'
          elsif grp.empty? then cells << { t: 'gap', x0: sa, x1: sb } if sb - sa > 3.0
          else out[:error] ||= spread(cells, grp, sa, sb)
          end
          cells << { t: 'dish', x0: edges[2 * gi + 1], x1: edges[2 * gi + 2], info: found[gi] } if gi < found.size
        end
      end
      out[:error] += DabinFurniture.round_hint(rndl, rndr, rad) if out[:error] && out[:error].include?('폭')
      return out if out[:error]
      ab = h - APRON                           # 상판 앞턱 아래 끝
      epb = DabinFurniture.respond_to?(:ep_back?) && DabinFurniture.ep_back?      # EP 를 문 뒤에 두면 EP 는 문 뒤에서 끝나고, 문이 EP 앞날까지 덮는다
      epm = epb ? 2.0 - ET : GAP
      epml = rndl || sur || wfl ? GAP : epm; epmr = rndr || sur || wfl ? GAP : epm      # 둥근 EP 는 늘 문 앞선까지 나온다 (문이 덮지 않는다)
      [[epl, 0.0, ewl, '왼쪽', (rndl ? :l : nil)], [epr, w - ewr, w, '오른쪽', (rndr ? :r : nil)]].each do |on, e0, e1, side, rn|
        next unless on
        if sur
          pt << ["서라운딩(#{side})", :fill, e0, e1, df - DT, df, 0.0, zt]
          # 트인 끝: 옆에서 통 옆판 · 다리가 보이지 않게 바깥쪽을 판으로 막는다 (바닥 ~ 상판 밑 · 서라운딩 뒤까지)
          so = side == '왼쪽' ? o[:so_l] : o[:so_r]
          pt << ["서라운딩 옆판(#{side})", :ep, (side == '왼쪽' ? e0 : e1 - ET), (side == '왼쪽' ? e0 + ET : e1), 0.0, df - DT, 0.0, zt] if so
        elsif wfl then pt << ["상판 내림(#{side})", :wfall, e0, e1, 0.0, dd, 0.0, zt]
        elsif rn then pt << ["EP(#{side}) 라운드", :ep, e0, e1, 0.0, df, 0.0, zt, DabinFurniture.round_mark(rn, rad)]
        else pt << ["EP(#{side})", :ep, e0, e1, 0.0, (epb ? df - DT - 2.0 : df), 0.0, zt]
        end
      end
      out[:tround] = { l: (rndl ? rad + OVER : nil), r: (rndr ? rad + OVER : nil) }      # 상판 앞 모서리 굴림 (문 앞으로 내민 만큼 더 크게 — 옆은 EP 와 같은 면, 앞은 그대로 내민다)
      kick = []                                # 걸레받이 구간 [x0, x1, 높이]
      kin = kh <= 15.0 + 0.01 ? DT + 2.0 : KICK_IN      # 걸레받이 없음(낮은 받침): 뒤로 숨기지 않고 붙박이장 좌대처럼 문 바로 뒤(20)까지 앞으로 낸다
      gkl = o[:gk].is_a?(Array) && o[:gk][0] && cl ? true : false; gkr = o[:gk].is_a?(Array) && o[:gk][1] && cr ? true : false      # ㄱ자 코너장이 붙는 끝
      [[cl, '왼쪽', fla, x0], [cr, '오른쪽', x1, frb]].each do |c, side, a, b|
        next unless c
        next if side == '왼쪽' ? gkl : gkr          # ㄱ자 코너장: 휠라 없이 두 문이 안쪽 모서리에서 만난다
        a -= DT if c[:t] == :butt && side == '왼쪽'                         # 앞에서 시작하는 쪽이 두께만큼 더 들어가 모서리를 빈틈없이 맞댄다
        b += DT if c[:t] == :butt && side == '오른쪽'
        pt << ["휠라(#{side})", :fill, a, b, df - DT, df, kh, zt]           # 사이마감: 걸레받이 위부터 상판 밑까지
        out[:notes] << (c[:t] == :butt ? "#{side} 끝: 코너 — 옆 하부장 앞에서 시작하고, 문 쪽에 휠라 #{FIL.round} 이 들어갑니다. 상판은 옆 장 상판에 맞닿습니다." : "#{side} 끝: 코너장 — 상판은 벽까지 가고, 옆 하부장에 가려지는 #{c[:bw].round} 은 문 없는 멍장(통만 있음)입니다. 문 쪽에 휠라 #{FIL.round}.")
      end
      kick << [fla - cin.call(cl, kin), x0, kh] if cl
      # 앞에서 시작하는 쪽(butt): 옆 장 통과 이 장 첫 칸 사이(사이마감 뒤)에 남는 빈 틈을 채움목으로 막는다
      if cl && cl[:t] == :butt && x0 - (fla - DT - BUMP) > 1.0 && !gkl      # (ㄱ자 코너장은 막지 않는다 — 두 장의 속이 한 통으로 이어진다)
        pt << ['코너 채움목(왼쪽)', :body, fla - DT - BUMP, x0, 0.0, cd - T, kh, zt]
      end
      if cr && cr[:t] == :butt && (frb + DT + BUMP) - x1 > 1.0 && !gkr
        pt << ['코너 채움목(오른쪽)', :body, x1, frb + DT + BUMP, 0.0, cd - T, kh, zt]
      end
      # 죽는 장(멍장): 옆 장에 가려지는 자리에도 통을 만든다 - 벽 쪽 옆판 · 밑판 · 뒷판 · 뒤 보강목 (문 쪽은 옆 칸 옆판이 막는다)
      cu = o[:cuse] || o[:cone] || gkl || gkr                # 멍장과 옆 칸 사이 옆판을 빼고 속을 트는 경우
      cext = {}                                # 코너 통에서 옆 칸과 한 장으로 잇는 멍장 속 범위 { '왼쪽' => [a, b] }
      [[cl, '왼쪽', 0.0, x0, 0.0, T], [cr, '오른쪽', x1, w, w - T, w]].each do |c, side, ba, bb, sa2, sb2|
        next unless c && c[:t] == :blind && bb - ba > 100.0
        if o[:cend].is_a?(Array) && o[:cend][side == '왼쪽' ? 0 : 1]      # (도안) 멍장 끝이 벽 없이 트여 있다: 그 끝을 EP 로 마감하고 통은 그만큼 줄인다
          pt << ["코너 EP(#{side})", :ep, (side == '왼쪽' ? 0.0 : w - ET), (side == '왼쪽' ? ET : w), 0.0, dd, 0.0, zt]
          if side == '왼쪽' then ba += ET; sa2 += ET; sb2 += ET
          else bb -= ET; sa2 -= ET; sb2 -= ET
          end
        end
        gk1 = side == '왼쪽' ? gkl : gkr           # ㄱ자 코너장의 벽까지 가는 쪽
        gke1 = gk1 && o[:gke].is_a?(Array) ? o[:gke][side == '왼쪽' ? 0 : 1].to_f : 0.0
        gkx = gke1 > 100.0 ? dd + gke1 + FIL - T : dc      # 옆 장 코너 문 통의 안쪽 끝 (이 장의 깊이 방향 자리)
        wt = gk1 ? BACK : T                      # ㄱ자 코너장: 벽 쪽 면은 옆판(18) 대신 뒷판과 같은 판(9) 한 장 — 옆 장의 뒷판 자리까지 한 면으로 이어진다 (이음선 · 턱 없이)
        ia = side == '왼쪽' ? ba + wt : ba; ib = side == '왼쪽' ? bb : bb - wt
        if cu                                     # 코너장(앞에서 쓰기) · 코너 통: 멍장과 옆 칸 사이 옆판을 빼고 속을 하나로 튼다 → 옆 칸 문으로 구석 안쪽까지 쓴다 (밑판 · 뒷판 · 보강목은 그 옆판 자리까지 이어 준다)
          side == '왼쪽' ? (ib += T) : (ia -= T)
        end
        if gk1
          pt << ["코너장 벽 쪽 판(#{side})", :back, (side == '왼쪽' ? sa2 : sb2 - BACK), (side == '왼쪽' ? sa2 + BACK : sb2), 0.0, gkx, kh, zt - T]
        else
          pt << ["멍장(#{side}) 옆판", :body, sa2, sb2, 0.0, dc, kh, zc - 30.0]             # 통 앞까지 꽉 채운다 (옆 장 통과 사이가 비어 보이지 않게)
          pt << ["멍장(#{side}) 옆판 따냄", :body, sa2, sb2, 0.0, cd - T, zc - 30.0, zt]     # 목찬넬 자리만큼만 앞이 따져 있다
        end
        adj = side == '왼쪽' ? cells.first : cells.last
        if (o[:cone] || (side == '왼쪽' ? gkl : gkr)) && adj && adj[:t] == 'door'   # 코너 통: 밑판 · 뒷판 · 뒤 보강목 · 선반을 옆 칸 것 한 장으로 구석 끝까지 잇는다
          cext[side] = [ia, ib]
        else
          pt << ["멍장(#{side}) 밑판", :body, ia, ib, 0.0, dc, kh, kh + T]
          pt << ["멍장(#{side}) 뒷판", :back, ia, ib, 0.0, BACK, kh + T, zt - T]
          pt << ["멍장(#{side}) 뒤 보강목", :body, ia, ib, BACK, BACK + 80.0, zt - T, zt]
        end
        pt << ["멍장(#{side}) 앞 보강목", :body, ia, ib, cd - T - 80.0, cd - T, zt - T, zt]      # 목찬넬 뒤에 붙는다
      end
      strips = []                              # 목찬넬 앞면 띠 [x0, x1, z0, z1] - 나중에 옆 칸과 이어 붙인다
      cells.each_with_index do |m, i|
        a = m[:x0]; b = m[:x1]; mw = b - a
        out[:mods] << { t: m[:t], x0: a, x1: b }
        nm = "#{i + 1}번 #{TYPES[m[:t]] || '마감판'}"
        next if m[:t] == 'void'                  # 빈 자리 (단계 화면에서 통을 빼고 남긴 자리): 상판만 지나가고 통 · 걸레받이 · 목찬넬은 만들지 않는다
        fa = a + (i.zero? && epl ? epml : (i.zero? && cl ? GAP : GAP / 2.0)); fb = b - (i == cells.size - 1 && epr ? epmr : (i == cells.size - 1 && cr ? GAP : GAP / 2.0))      # 앞판 좌우 끝
        gl = gkl && i.zero?; gr = gkr && i == cells.size - 1          # 이 칸이 ㄱ자 코너장의 문 칸인가
        # 휠라 없이 두 문이 안쪽 모서리에서 만난다 (상부장 코너 활용과 같게): 벽까지 가는 장(blind)의 문이 모서리 끝(옆 장 문 뒷면 자리)까지 길게 가고, 옆 장(butt)의 문은 그 문 앞에서 틈만큼 띄우고 멈춘다
        fa = (cl[:t] == :blind ? a - FIL - DT : a - FIL + GAP) if gl
        fb = (cr[:t] == :blind ? b + FIL + DT : b + FIL - GAP) if gr
        ea = i.zero? && cext['왼쪽'] ? cext['왼쪽'][0] : a + T; eb = i == cells.size - 1 && cext['오른쪽'] ? cext['오른쪽'][1] : b - T      # 통 속 좌우 끝 (코너 통이면 구석 끝까지)
        sfr = [cd - T - 20.0, dc - 102.0].min      # 코너 통의 선반 앞 끝
        # ㄱ자 코너장 (상부장과 같은 방식): 벽까지 가는 장(blind)이 밑판 · 선반을 옆 장 코너 문 통 속까지 ㄱ자 한 장으로 짜고, 옆 장(butt)의 코너 문 통은 그 판들을 넣지 않는다
        gbutt = (gl && cl[:t] == :butt) || (gr && cr[:t] == :butt)
        gex = 0.0
        gex = dd + o[:gke][0].to_f + FIL - T if gl && cl[:t] == :blind && o[:gke].is_a?(Array) && o[:gke][0].to_f > 100.0      # 옆 장 코너 문 통의 안쪽 끝 (이 장의 깊이 방향 자리)
        gex = dd + o[:gke][1].to_f + FIL - T if gr && cr[:t] == :blind && o[:gke].is_a?(Array) && o[:gke][1].to_f > 100.0
        gell = lambda do |front|                   # front = 그 판의 앞날. 코너 쪽 끝이 옆 장 속으로 뻗는 ㄱ자 한 장
          next [] unless gex > front + 50.0
          [{ ell: (gl ? [ea, front, front, gex] : [w - front, eb, front, gex]) }]
        end
        sea = ea; seb = eb
        bea = gl && cl[:t] == :butt ? a - FIL - (df - dc) : ea; beb = gr && cr[:t] == :butt ? b + FIL + (df - dc) : eb      # 옆 장(butt)의 코너 문 통: 뒷판 · 뒤 보강목은 벽까지 가는 장의 옆판 끝까지 이어서 벽이 보이지 않게
        if m[:t] == 'gap'
          strips << [a, b, zc - 30.0, zt]
          pt << ["#{nm}", :fill, fa, fb, df - DT, df, kh, zc]
          kick << [a, b, kh]
          out[:notes] << "식기세척기 옆에 #{mw.round}mm 가 남아 마감판으로 막았습니다. 칸을 ◀ ▶ 로 옮겨 그 자리에 넣을 수 있습니다." if mw > 150.0
        elsif m[:t] == 'dish'
          ds = m[:info] || o[:dish]
          dh = ds ? ds[:h] : 815.0; ddp = ds ? ds[:d] : 570.0; toe = ds ? ds[:toe] : 100.0
          if m[:info]
            back = ds[:back]
            off = back + ddp - df
            out[:notes] << "놓여 있는 식기세척기 앞면이 하부장 문 앞선보다 #{off.abs.round}mm #{off > 0 ? '앞으로 나와' : '뒤로 들어가'} 있습니다 (상판 깊이 #{(back + ddp + OVER + o[:bp].to_f).round} 이면 딱 맞습니다)." if off.abs > 3.0
          else
            back = df - ddp
            out[:notes] << "식기세척기 깊이 #{ddp.round} 가 들어가려면 상판 깊이가 #{(ddp + OVER + o[:bp].to_f).round} 이상이어야 합니다. 지금은 앞으로 #{(-back).round}mm 튀어나옵니다." if back < -0.5
            back = [back, 0.0].max
            out[:dishes] << { xc: (a + b) / 2.0, back: back } if o[:dish]
            out[:notes] << '가전 루비가 꺼져 있어 식기세척기 자리만 비워 둡니다.' unless o[:dish]
          end
          out[:shown] << { xc: (a + b) / 2.0, back: back, h: dh, d: ddp, x0: a, x1: b, found: m[:info] ? true : false }
          if zt < dh - 0.5
            out[:notes] << "상판 밑 높이 #{zt.round} 가 식기세척기 높이 #{dh.round} 보다 낮습니다 (설치 불가). 박스를 #{(dh + o[:top_t]).round} 이상으로 높여 주세요."
          elsif zt - dh > 6.0                  # 식세기 위로도 목찬넬 줄이 이어진다. 더 남으면 그 아래를 마감판으로 메운다
            strips << [a, b, [dh + 3.0, zc - 30.0].max, zt]
            pt << ["#{nm} 위 마감판", :fill, fa, fb, df - DT, df, dh + 3.0, zc] if zc - dh > 13.0
          end
          if toe <= 0.0
            out[:notes] << '프리스탠딩 식기세척기는 그 앞의 걸레받이를 잘라 냅니다.'
          else                                 # 식세기 앞 걸레받이는 문 아래 끝까지 올려 틈이 없게 한다
            out[:notes] << "식기세척기 문 아래 끝이 #{toe.round} 이라 그 앞 걸레받이만 #{toe.round} 높이입니다. 걸레받이 #{kh.round} 에 맞는 모델을 고르면 한 줄로 이어집니다 (LG 는 DEE6BG 가 100용)." if (toe - kh).abs > 20.0 && kh >= 50.0
            kick << [a, b, (toe - kh).abs > 20.0 ? toe - 2.0 : [toe - 2.0, kh].max]
          end
        elsif m[:t] == 'rice'
          # 밥솥장: 위는 밥솥 칸(ㅁ자 테두리가 문 앞선까지 나오고, 위 목찬넬 없이 상판 밑에 딱 붙는다 · 앞으로 빼는 레일 선반),
          #         그 밑에 목찬넬 한 줄, 맨 아래는 서랍 한 칸
          kick << [a, b, kh]
          bh = [[460.0, (zt - kh) * 0.62].min, 300.0].max          # 밥솥 칸 겉 높이 (바닥판 밑 ~ 상판 밑)
          zb2 = zt - bh                                            # 밥솥 칸 바닥판 밑 = 목찬넬 입구 위 끝
          zm = zb2 - ch                                            # 서랍 위 끝
          ia2 = a + T; ib2 = b - T
          [[a, a + T, '왼쪽'], [b - T, b, '오른쪽']].each do |sx0, sx1, side|
            pt << ["#{nm} 옆판(#{side}) 아래", :body, sx0, sx1, 0.0, dc, kh, zm - 20.0]
            pt << ["#{nm} 옆판(#{side}) 따냄", :body, sx0, sx1, 0.0, cd - T, zm - 20.0, zb2]      # 목찬넬 자리는 따낸다
            pt << ["#{nm} 옆판(#{side}) 밥솥 칸", :fill, sx0, sx1, 0.0, df, zb2, zt]               # ㅁ자 테두리의 양옆: 문 앞선까지 나오고 상판 밑에 붙는다
          end
          pt << ["#{nm} 밑판", :body, ia2, ib2, 0.0, dc, kh, kh + T]
          pt << ["#{nm} 뒷판", :back, ia2, ib2, 0.0, BACK, kh + T, zb2]
          pt << ["#{nm} 밥솥 칸 뒷판", :fill, ia2, ib2, 0.0, BACK, zb2, zt - T]          # 밥솥 칸은 열려 있어 다 보인다 → 안쪽 판이 아니라 마감판 (문과 같이 칠해진다)
          strips << [a, b, zm - 20.0, zb2]                         # 서랍과 밥솥 칸 사이 목찬넬 (위쪽은 밥솥 칸 바닥이 바로 덮는다)
          pt << ["#{nm} 목찬넬 아래 턱", :chan, a, b, cd, dc, zm - 20.0, zm - 8.0]
          zr = zb2 + T                                             # 밥솥 칸 바닥 윗면
          pt << ["#{nm} 밥솥 칸 바닥 (ㅁ자 아래)", :fill, ia2, ib2, BACK, df, zb2, zr]
          pt << ["#{nm} 밥솥 칸 윗판 (ㅁ자 위)", :fill, ia2, ib2, BACK, df, zt - T, zt]
          # 밥솥 레일 선반 (앞으로 빼는 선반): 바닥판 + 3면 턱 + 앞 마감판. 레일은 선반 밑에 숨는 블룸 언더레일 (서랍과 같은 것)
          ra = ia2 + 5.0; rb2 = ib2 - 5.0; tf = df - DT; ty = zr + 28.0          # ty = 선반 바닥판 밑 (언더레일 위)
          pt << ["#{nm} 밥솥 선반 바닥", :fill, ra, rb2, 40.0, tf, ty, ty + T]
          pt << ["#{nm} 밥솥 선반 날개(왼쪽)", :fill, ra, ra + 12.0, 52.0, tf, ty + T, ty + T + 22.0]
          pt << ["#{nm} 밥솥 선반 날개(오른쪽)", :fill, rb2 - 12.0, rb2, 52.0, tf, ty + T, ty + T + 22.0]
          pt << ["#{nm} 밥솥 선반 날개(뒤)", :fill, ra, rb2, 40.0, 52.0, ty + T, ty + T + 22.0]
          pt << ["#{nm} 밥솥 레일 앞 마감판", :door, ia2 + 1.5, ib2 - 1.5, tf, df, zr + 1.5, zr + 82.0]
          pt << ["#{nm} 서랍", :door, fa, fb, df - DT, df, kh, zm]
          # 문 열기 버튼: 밥솥 레일 선반(앞 마감판을 누르면 선반째 빠진다) · 아래 서랍(서랍통 + 언더레일)
          (out[:slides] ||= []) << { front: "#{nm} 밥솥 레일 앞 마감판", d: [dc - 160.0, 380.0].min,
                                     mates: ["#{nm} 밥솥 선반 바닥", "#{nm} 밥솥 선반 날개(왼쪽)", "#{nm} 밥솥 선반 날개(오른쪽)", "#{nm} 밥솥 선반 날개(뒤)"],
                                     rail: { a: ia2, b: ib2, z: zr + 1.0, tag: "#{nm} 밥솥 선반" } }
          (out[:drawers] ||= []) << { name: "#{nm} 서랍", a: a + T, b: b - T, z0: kh, z1: zm, base: kh + T, low: false, inner: false }
          out[:mods].last[:rice] = [zr, zt - T]
          out[:notes] << "밥솥장 #{mw.round}: 밥솥 칸 안 높이 #{(zt - T - zr).round} · 안쪽 폭 #{(mw - 2 * T).round} (레일 선반) · 위 목찬넬 없이 상판 밑에 붙습니다. 그 밑에 목찬넬 + 서랍 한 칸 (높이 #{(zm - kh).round})."
          out[:notes] << "밥솥장 서랍 높이가 #{(zm - kh).round} 로 낮습니다. 하부장 높이를 확인해 주세요." if zm - kh < 120.0
        else
          # 로봇청소기장: 아래를 스테이션 높이만큼 비우고(걸레받이 없음) 그 위에 문을 단다
          # 제조사 설치 가이드에 설치 공간이 있으면 그 치수대로 (더 커도 됨), 없으면 제품 크기 + 20
          rf = m[:t] == 'robo' ? o[:robo] : nil
          sp = rf && rf[:space] ? rf[:space][0] : nil
          rb = m[:t] == 'robo' ? (sp ? sp[1] : (rf ? rf[:sh] + 20.0 : 350.0)) : nil
          base = rb ? [rb, kh].max : kh
          kick << [a, b, kh] unless rb
          open_h = nil
          if rb
            open_h = base <= 200.0 ? base : [(rf ? rf[:rh] : 100.0) + 35.0, base].min    # 로봇이 드나드는 입구 (삼성 가이드: 135 이상). 걸레받이 공간형은 전체가 열림
            out[:mods].last[:nh] = open_h
            put = rf && o[:robo_put]
            # 최소 규격: 로청장이 그 제품보다 작으면 억지로 넣지 않는다 (자리만 만들고, 이유를 알려 준다)
            bad = put ? Lower.robo_fit(rf, mw, zc, dd) : nil
            if bad
              put = false
              out[:notes] << "로봇청소기(#{rf[:brand]} #{rf[:name]})를 넣지 않았습니다 — #{bad}. 로청장을 키우거나 다른 제품을 골라 주세요."
              (out[:warns] ||= []) << "로봇청소기를 넣지 않았습니다 — #{bad}"
            end
            out[:robos] << { xc: (a + b) / 2.0 } if put
            if rf
              nm2 = "#{rf[:brand]} #{rf[:name]}"
              if sp
                out[:notes] << "로봇청소기장 (#{nm2}) 설치 가이드: 공간 폭 #{sp[0].round} · 높이 #{sp[1].round} · 깊이 #{sp[2].round} 이상#{rf[:clear] && rf[:clear][:front] ? " · 앞 #{rf[:clear][:front].round} 비울 것" : ''}. 안 높이 #{base.round} · 입구 높이 #{open_h.round} 로 만들었습니다."
                inw = base > 200.0 ? mw - 2 * T : mw
                out[:notes] << "가이드보다 좁습니다: 로봇청소기장 안쪽 폭 #{inw.round} < #{sp[0].round}. 칸 폭을 #{(sp[0] + (base > 200.0 ? 2 * T : 0)).round} 이상으로 해 주세요." if inw < sp[0] - 0.5
                out[:notes] << "가이드보다 얕습니다: 하부장 깊이 #{dd.round} < #{sp[2].round}." if sp[2] <= 700.0 && dd < sp[2] - 0.5
              else
                out[:notes] << "로봇청소기장 (#{nm2}): 가구장 안 설치 가이드가 없는 제품이라 제품 크기(#{rf[:sw].round} × #{rf[:sh].round} × #{rf[:sd].round}) + 20 여유로 잡았습니다. 안 높이 #{base.round} · 입구 높이 #{open_h.round}."
                out[:notes] << "스테이션 폭 #{rf[:sw].round} 에 비해 로봇청소기장 안쪽 폭 #{(mw - 2 * T).round} 이 좁습니다." if mw - 2 * T < rf[:sw] + 10.0
                out[:notes] << "스테이션 깊이 #{rf[:sd].round} 가 하부장 깊이보다 깊어 앞으로 나옵니다." if rf[:sd] > df
              end
              out[:notes] << '로봇청소기는 넣지 않고 자리만 만듭니다.' unless put
            end
          end
          z0 = rb ? open_h : base; z1 = zc
          drw = %w[drawer cook].include?(m[:t])
          two = m[:n] == 2                                         # 서랍 2단 (기본 3단)
          ht = [150.0, (z1 - z0) * 0.24].min                       # 3단의 맨 위 서랍 높이
          hr = two ? (z1 - z0 - ch) / 2.0 : (z1 - z0 - ht - ch * 2) / 2.0   # 아래 서랍 높이
          mids = drw ? (two ? [z0 + hr] : [z0 + hr, z0 + hr * 2 + ch]) : []   # 서랍 사이 목찬넬의 아래 끝 (서랍마다 한 줄씩)
          bowl = m[:t] == 'sink' && o[:sink] && out[:sink].nil? ? o[:sink] : nil
          # 통: 옆판은 목찬넬 자리만큼 앞이 따져 있다
          cuts = mids.map { |zm| [zm - 20.0, zm + ch + 20.0] } + [[zc - 30.0, zt]]
          [[a, a + T, '왼쪽'], [b - T, b, '오른쪽']].each do |sx0, sx1, side|
            next if (cu && !rb && ((side == '왼쪽' && i.zero? && cl && cl[:t] == :blind) || (side == '오른쪽' && i == cells.size - 1 && cr && cr[:t] == :blind))) || (side == '왼쪽' && gl) || (side == '오른쪽' && gr)      # 코너장: 멍장 쪽 옆판은 세우지 않는다
            zz = rb ? (base > 200.0 ? 0.0 : base) : kh      # 걸레받이 공간형(히든스테이션)은 옆판이 그 공간 위에서 시작한다 → 입구가 칸 폭 전체
            cuts.each_with_index do |(c0, c1), k|
              pt << ["#{nm} 옆판(#{side}) #{k + 1}", :body, sx0, sx1, 0.0, dc, zz, c0]
              pt << ["#{nm} 옆판(#{side}) 따냄 #{k + 1}", :body, sx0, sx1, 0.0, cd - T, c0, c1]
              zz = c1
            end
          end
          pt << (["#{nm} 밑판", :body, ea, eb, 0.0, dc, base, base + T] + gell.call(dc)) unless gbutt
          pt << ["#{nm} 뒤 보강목", :body, bea, beb, BACK, BACK + 80.0, zt - T, zt] unless bowl || (m[:t] == 'cook' && o[:cook])   # 인덕션 몸통 자리에는 보강목을 두지 않는다
          pt << ["#{nm} 뒷판", :back, bea, beb, 0.0, BACK, base + T, zt - T] unless gbutt      # (ㄱ자 코너장의 옆 장 쪽: 벽 쪽 면은 벽까지 가는 장이 한 장으로 댄다)
                # 싱크볼장도 뒷판을 막는다
          # 거실 쪽으로 여는 로봇청소기장(코너 장 · 뒤쪽 수납): 뒤에 벽이 없으므로 로봇청소기 자리 뒤도 뒷판으로 막는다
          pt << ["#{nm} 아래 뒷판", :back, (base > 200.0 ? a + T : a), (base > 200.0 ? b - T : b), 0.0, BACK, 0.0, base] if rb && o[:rback]
          # 목찬넬: 상판 밑 한 줄 (ㄴ자) + 서랍 사이마다 한 줄 (ㄷ자)
          strips << [a, b, zc - 30.0, zt]
          # 코너 쪽 끝 칸: 턱도 앞판(목찬넬)처럼 코너 안쪽까지 간다 — 두 장의 턱이 안쪽 모서리에서 빈틈없이 ㄱ자로 만난다 (칸 끝에서 멈추면 휠라 뒤로 턱이 끊겨 보인다)
          tkl = gl || (cl && i.zero?); tkr = gr || (cr && i == cells.size - 1)
          tka = tkl ? a - FIL - (cl[:t] == :blind ? df - cd : df - dc) : a; tkb = tkr ? b + FIL + (cr[:t] == :blind ? df - cd : df - dc) : b
          pt << ["#{nm} 목찬넬(위) 턱", :chan, tka, tkb, cd, dc, zc - 30.0, zc - 12.0]      # (ㄱ자 코너장: 휠라가 없으므로 턱이 문 끝까지 간다)
          mids.each_with_index do |zm, k|
            strips << [a, b, zm - 20.0, zm + ch + 20.0]
            pt << ["#{nm} 목찬넬 #{k + 2} 아래 턱", :chan, a, b, cd, dc, zm - 20.0, zm - 8.0]
            pt << ["#{nm} 목찬넬 #{k + 2} 위 턱", :chan, a, b, cd, dc, zm + ch + 8.0, zm + ch + 20.0]
          end
          out[:notes] << "싱크볼장 #{mw.round}: 안쪽 폭 #{(mw - 2 * T).round} (이 폭에 맞는 싱크볼을 고르세요)." if m[:t] == 'sink'
          if m[:t] == 'door'
            zs = kh + T + (zc - kh - 2 * T) / 2.0
            pt << (["#{nm} 선반", :shelf, sea, seb, BACK, (ea < a + T - 1.0 || eb > b - T + 1.0 ? sfr : cd - T - 20.0), zs - T / 2.0, zs + T / 2.0] + gell.call(sfr)) unless gbutt
          end
          # 앞판
          if drw
            zz = z0
            (mids + [nil]).each_with_index do |zm, k|
              z_end = zm || zc
              pt << ["#{nm} 서랍 #{mids.size + 1 - k}", :door, fa, fb, df - DT, df, zz, z_end]
              # 서랍통 · 언더레일을 넣을 자리 (통 안쪽 폭 · 앞판 높이 · 그 아래 막힌 면)
              (out[:drawers] ||= []) << { name: "#{nm} 서랍 #{mids.size + 1 - k}", a: a + T, b: b - T, z0: zz, z1: z_end, base: (k.zero? ? base + T : zz), low: (zm.nil? && m[:t] == 'cook' && o[:cook] ? true : false), ztop: (zm.nil? && m[:t] == 'cook' && o[:cook] ? zt + o[:top_t].to_f - 80.0 : nil), inner: (zm.nil? && %w[drawer cook].include?(m[:t]) && two ? true : false) }      # 2단이면 윗서랍에 속서랍 (인덕션장도 — 속서랍 위 끝이 인덕션 몸통 자리보다 아래다)
              zz = z_end + ch
            end
          elsif m[:t] == 'mang'
            pt << ["#{nm} 앞판", :door, fa, fb, df - DT, df, z0, z1]
            (out[:mangs] ||= []) << { name: "#{nm} 앞판", a: a + T, b: b - T, z0: z0, z1: z1, base: base + T }
          else
            n = m[:dn].to_i > 0 ? m[:dn].to_i : (fb - fa > 550.0 ? 2 : 1)
            dw = (fb - fa - GAP * (n - 1)) / n
            # 경첩 (상부장과 같은 블룸 경첩 · 문 열기 버튼으로 여닫는다): 두 짝이면 바깥쪽 옆판, 한 짝이면 왼쪽 옆판 — 장의 오른쪽 끝에서 끝나는 한 짝 문만 오른쪽 옆판 (손잡이 반대쪽).
            #   옆판이 없는 자리(세 짝의 가운데 문 · 코너장의 멍장 쪽 문)에는 상부장처럼 경첩대(경첩을 다는 세로 판)를 세워서 단다
            nol = (cu && !rb && i.zero? && cl && cl[:t] == :blind) || gl             # 코너장: 멍장 쪽 옆판이 없다
            nor = (cu && !rb && i == cells.size - 1 && cr && cr[:t] == :blind) || gr
            ptop = bowl ? zt - 215.0 : zc - 30.0                                   # 경첩대 위 끝 (싱크볼이 있으면 볼 밑까지만)
            pt << ["#{nm} 경첩대(왼쪽)", :body, a, a + T, dc - 100.0, dc, z0 + T, ptop] if nol && !gl
            pt << ["#{nm} 경첩대(오른쪽)", :body, b - T, b, dc - 100.0, dc, z0 + T, ptop] if nor && !gr
            n.times do |k|
              da = fa + (dw + GAP) * k; db = da + dw
              pt << ["#{nm} 문 #{k + 1}", :door, da, db, df - DT, df, z0, z1]
              mid = n >= 3 && k.positive? && k < n - 1
              left = n == 2 ? k.zero? : !(i == cells.size - 1 && i.positive?)
              left = k.zero? if n >= 3
              left = true if mid
              left = true if nol && n == 1         # 코너장 옆의 한 짝 문: 구석 쪽(경첩대)에 경첩을 단다 → 문이 구석 반대쪽으로 열려 안쪽까지 손이 닿는다
              left = false if nor && n == 1
              left = false if gl && n == 1         # ㄱ자 코너장: 경첩은 구석 반대쪽 옆판에 (문 두 짝이 구석에서 벌어진다)
              left = true if gr && n == 1
              hx = left ? a + T : b - T; htop = zc - 30.0
              if mid                               # 가운데 문: 왼쪽 문과의 사이에 경첩대를 세우고 거기에 단다
                bx = da - GAP / 2.0
                pt << ["#{nm} 경첩대 #{k}", :body, bx, bx + T, dc - 100.0, dc, z0 + T, ptop]
                # 싱크볼 밑에서 끊긴 경첩대는 혼자 서 있을 수 없다 → 볼 앞쪽으로 얇은 세로 판을 올려 위 목대(목찬넬)에 고정한다
                pt << ["#{nm} 경첩대 #{k} 위", :body, bx, bx + T, dc - 50.0, dc, ptop, zc - 30.0] if bowl && zc - 30.0 > ptop + 1.0      # (같은 판이 볼 앞으로 좁아져서 위 목대까지 올라간다 — 옆으로 덧댄 판은 없앴다)
                hx = bx + T; htop = ptop
              end
              htop = ptop if (left && nol) || (!left && nor)
              if o[:handle].to_s == 'push'        # 푸시: 문이 열리는 쪽 위, 상판 밑 앞 보강목에 블룸 팁온을 매립한다
                px = left ? db - 45.0 : da + 45.0
                (out[:pushes] ||= []) << { door: "#{nm} 문 #{k + 1}", x: px, z: zt - T / 2.0, d: dc, bk: df - DT }
                # 팁온 몸통(길이 50)이 목대 뒤로 드러나지 않게, 목대 뒤에 눕힌 판을 붙이고 그 속에 묻는다 (싱크볼 · 인덕션 자리는 팁온 자리에만 토막)
                if bowl then pt << ["#{nm} 팁온 받침 #{k + 1}", :body, [px - 30.0, a + T].max, [px + 30.0, b - T].min, dc - T - 62.0, dc - T, zt - T, zt]
                elsif pt.none? { |e| e[0] == "#{nm} 앞 보강목" } then pt << ["#{nm} 앞 보강목", :body, a + T, b - T, dc - T - 62.0, dc - T, zt - T, zt]
                end
              end
              next if !defined?(DabinFurniture::Upper) || !DabinFurniture::Upper.respond_to?(:hinge_zs)
              shz = m[:t] == 'door' ? [kh + T + (zc - kh - 2 * T) / 2.0] : []
              DabinFurniture::Upper.hinge_zs(z0 + T, htop, htop - z0, shz).each do |hz|
                wide = (gl || gr) && n == 1          # ㄱ자 코너장의 문: 상부장 코너 활용과 같은 155° 경첩 (문 앞면 모서리 바로 앞을 축으로 돌아, 활짝 열려도 옆 문을 파고들지 않는다)
                (out[:hinges] ||= []) << { x: hx, sg: (left ? 1 : -1), z: hz, d: dc, mx: (left ? da + 14.0 : db - 14.0), door: "#{nm} 문 #{k + 1}",
                                           px: (wide ? (left ? da : db) : (left ? da + 7.5 : db - 7.5)), py: (wide ? df + 3.0 : df - DT + 10.5), mxa: (wide ? 155.0 : 90.0), cor: (wide ? 0 : 1) }      # (cor 1 = 늘 90° 까지만: 더 열리면 옆 문 · 옆 장과 겹친다)
              end
            end
          end
          # 싱크볼: 장 가운데, 볼 앞 끝이 상판 앞에서 75 들어간 자리. 상판은 볼 안쪽 치수대로 뚫는다 (언더 설치)
          if bowl
            cx = (a + b) / 2.0; dcen = dd - 75.0 - bowl[:d] / 2.0
            out[:sink] = { cx: cx, dcen: dcen, zt: zt, fam: bowl }
            out[:holes] << Lower.rr(cx, dcen, bowl[:iw], bowl[:idp], bowl[:r])
            out[:notes] << "#{bowl[:name]} 은 장 폭 #{(bowl[:w] + 40).round} 이상이 필요합니다. 지금 싱크볼장은 #{mw.round} 입니다." if mw < bowl[:w] + 36.0 - 0.5
            out[:notes] << "#{bowl[:name]} (깊이 #{bowl[:d].round}) 에 비해 상판 깊이가 얕습니다. 볼 뒤가 벽에서 #{(dcen - bowl[:d] / 2.0).round}mm 입니다." if dcen - bowl[:d] / 2.0 < 40.0
          end
          # 인덕션: 인덕션장 가운데에 놓고 상판을 타공 치수대로 뚫는다
          if m[:t] == 'cook' && o[:cook]
            cf = o[:cook][:fam]
            hw = cf[:cw] / 2.0; hd = cf[:cd] / 2.0; cx = (a + b) / 2.0
            # 가전이 들어가는 게 먼저: 타공(몸통) 앞 끝이 목찬넬 뒤에서 5 떨어지게 인덕션을 뒤로 물린다
            dcen = [dd / 2.0, cd - T - 5.0 - hd].min
            out[:cooks] << { xc: cx, dcen: dcen, w: cf[:w], d: cf[:d] }
            out[:holes] << [[cx - hw, dcen - hd], [cx + hw, dcen - hd], [cx + hw, dcen + hd], [cx - hw, dcen + hd]] if o[:cook][:cut]
            out[:notes] << "인덕션 몸통이 목찬넬과 겹치지 않게 뒤로 #{(dd / 2.0 - dcen).round}mm 물렸습니다 (상판 앞에서 유리 앞 끝까지 #{(dd - dcen - cf[:d] / 2.0).round})." if dd / 2.0 - dcen > 0.5
            out[:notes] << "상판 깊이가 얕아 인덕션 타공 뒤가 벽에서 #{(dcen - hd).round}mm 입니다." if dcen - hd < 30.0
            out[:notes] << "인덕션 타공 폭 #{cf[:cw].round} 에 비해 인덕션장 #{mw.round} 이 좁습니다 (600 이상 권장)." if mw < cf[:cw] + 36.0
          end
        end
      end
      # 목찬넬: 보이는 부분(문 위 끝 ~ 상판)은 전체 길이 한 줄로, 그 아래 숨는 부분과 서랍 사이 줄은 높이가 같은 옆 칸끼리 이어 붙인다
      unless strips.empty?
        tops = strips.select { |q| (q[3] - zt).abs < 0.01 }
        rice_any = cells.any? { |c| c[:t] == 'rice' }             # 밥솥장은 위 목찬넬이 없다 (밥솥 칸이 상판 밑까지 올라간다)
        tops = strips if tops.empty? && !rice_any
        low = tops.empty? ? zc - 2.0 : [tops.map { |q| q[2] }.max, zc - 2.0].min
        # 위 목찬넬은 이어진 구간마다 한 장 (밥솥장 자리에서는 끊긴다)
        truns = []
        tops.sort_by { |q| q[0] }.each { |q| truns.last && (truns.last[1] - q[0]).abs < 0.01 ? truns.last[1] = q[1] : truns << [q[0], q[1]] }
        unless truns.empty?
          truns.first[0] = fla - cin.call(cl, df - cd) if cl && cells.first[:t] != 'rice'          # 코너 쪽은 옆 장 목찬넬 면까지 들어가서 ㄱ자로 만난다
          truns.last[1] = frb + cin.call(cr, df - cd) if cr && cells.last[:t] != 'rice'
        end
        truns.each_with_index { |(tx0, tx1), k| pt << [k.zero? ? '목찬넬(위)' : "목찬넬(위) #{k + 1}", :chan, tx0, tx1, cd - T, cd, low, zt] }                # 문 뒤로 내려가는 부분까지 한 장 (중간에 가로선이 생기지 않게). 보이는 높이 = ch
        rest = (strips - tops).map { |q| [q[0], q[1], q[2], q[3], :chan] } +                   # 서랍 사이 목찬넬도 한 장으로 (위아래 숨는 부분을 따로 만들면 가로선이 생긴다)
               tops.select { |q| q[2] < low - 0.01 }.map { |q| [q[0], q[1], q[2], low, :chanh] }
        rest.group_by { |q| [q[2].round(1), q[3].round(1), q[4]] }.each_value do |grp|
          runs2 = []
          grp.sort_by { |q| q[0] }.each { |q| runs2.last && (runs2.last[1] - q[0]).abs < 0.01 ? runs2.last[1] = q[1] : runs2 << q.dup }
          runs2.each { |q| pt << ["목찬넬 #{pt.size}", q[4], q[0], q[1], cd - T, cd, q[2], q[3]] }
        end
      end
      # 걸레받이: 같은 높이로 이어지는 구간은 한 장으로
      kd1 = ([df - kin] + out[:shown].map { |q| q[:back] + q[:d] - 70.0 + 2.0 }).max   # 식기세척기 받침(문 앞에서 70 들어감)보다 뒤로 가지 않게
      out[:kd1] = kd1
      kick << [x1, frb + cin.call(cr, kin), kh] if cr
      runs = []
      kick.each { |ka, kb, khh| runs.last && (runs.last[1] - ka).abs < 0.01 && (runs.last[2] - khh).abs < 0.01 ? runs.last[1] = kb : runs << [ka, kb, khh] }
      runs.each_with_index { |(ka, kb, khh), i| pt << ["걸레받이 #{i + 1}", :kick, ka, kb, kd1 - T, kd1, 0.0, khh] }
      pt.reject! { |q| q[5] - q[4] < 0.01 || q[7] - q[6] < 0.01 || q[3] - q[2] < 0.01 } if o[:nochan] || o[:bevel]      # 목찬넬 없음: 두께가 0 이 된 턱은 뺀다 (목찬넬 앞판은 통 앞의 보강목으로 남는다)
      pt.each { |q| q[1] = :body if %i[chan chanh].include?(q[1]) } if o[:nochan]      # 문 뒤에 숨는 보강목이므로 통과 같은 판으로
      pt << ['상판', :top, ta, tb, 0.0, dd, zt, h]
      # 코너에서 상판이 한 장처럼 이어지게: 옆 장 상판이 와서 붙는 자리의 선과 면을 없앤다
      #   front = 이 상판 앞면에서 옆 상판이 붙는 구간 [x0, x1] (벽 끝까지 가는 쪽) · ends = 옆 상판에 맞닿는 끝 (:l / :r, 앞에서 시작하는 쪽)
      out[:tjoin] = { front: [], ends: [] }
      [[cl, :l], [cr, :r]].each do |c, side|
        next unless c
        if c[:t] == :butt then out[:tjoin][:ends] << side
        else out[:tjoin][:front] << (side == :l ? [0.0, c[:bw].to_f] : [w - c[:bw].to_f, w])
        end
      end
      out
    end

    module Build
      def self.mat(model, kind)
        # 안쪽(통·뒷판·선반)은 모든 가구가 붙박이장 안쪽과 같은 색(한솔 페즈크림)으로 통일. 겉은 색 없이 둬서 직접 칠한다
        return Closet::Build.inner(model) if %i[body back shelf].include?(kind) && defined?(Closet::Build) && Closet::Build.respond_to?(:inner)
        name = "다빈_가구_#{NAMES[kind]}"
        m = model.materials[name]
        if m.nil?
          m = model.materials.add(name)
          m.color = Sketchup::Color.new(*COLORS[kind])
        elsif OLD_COLORS[kind] && m.texture.nil? && ([OLD_COLORS[kind]] + (%i[chan chanh].include?(kind) ? [[212, 211, 206]] : [])).include?(m.color.to_a[0, 3])
          m.color = Sketchup::Color.new(*COLORS[kind])        # 예전의 어두운 기본색 그대로면 밝은 색으로
        end
        m
      end

      # 상판: 싱크볼 자리가 뚫린 한 덩어리
      #   round = { l: 반지름, r: 반지름 } — 끝 라운드: 그쪽 앞 모서리를 둥글린다 (둥근 EP 를 따라가는 상판)
      #   notch = { x0, x1, d } — 단이 진 아일랜드: 뒤쪽 한 끝의 네모(가로 x0~x1 · 뒤에서 d 까지)를 뺀 ㄱ자 한 장
      def self.top(ents, part, holes, m, join = nil, round = nil, notch = nil)
        _n, _k, x0, x1, d0, d1, z0, z1 = part
        g = ents.add_group
        rl = round && round[:l] ? [round[:l].to_f, (x1 - x0) / 2.0, d1 - d0].min : 0.0
        rr = round && round[:r] ? [round[:r].to_f, (x1 - x0) / 2.0, d1 - d0].min : 0.0
        xy = [[x0, d0], [x1, d0]]                                  # 위에서 본 테두리 [x, 벽에서 나온 거리]: 뒤 왼쪽 → 뒤 오른쪽 → 앞 오른쪽 → 앞 왼쪽
        nt = notch && notch[:db].to_f - notch[:da].to_f > 1.0 && notch[:x1].to_f - notch[:x0].to_f > 1.0 ? notch : nil
        nleft = nt && nt[:x0].to_f <= x0 + 1.0 && nt[:x1].to_f < x1 - 1.0
        nright = nt && !nleft && nt[:x1].to_f >= x1 - 1.0 && nt[:x0].to_f > x0 + 1.0
        nback = nt && nt[:da].to_f <= d0 + 1.0 && nt[:db].to_f < d1 - 1.0          # 뒤쪽 모서리가 빠진다
        nfront = nt && !nback && nt[:db].to_f >= d1 - 1.0 && nt[:da].to_f > d0 + 1.0  # 앞쪽 모서리가 빠진다
        if nfront && (nleft || nright)            # 앞쪽이 빠진 모양은 테두리를 여기서 다 정한다 (둥근 모서리 없음)
          na = nt[:da].to_f
          xy = nleft ? [[x0, d0], [x1, d0], [x1, d1], [nt[:x1].to_f, d1], [nt[:x1].to_f, na], [x0, na]] : [[x0, d0], [x1, d0], [x1, na], [nt[:x0].to_f, na], [nt[:x0].to_f, d1], [x0, d1]]
          rl = rr = 0.0
          whole = true
        end
        nleft = nright = false unless nback
        xy = [[nt[:x1].to_f, d0], [x1, d0]] if nleft
        xy = [[x0, d0], [nt[:x0].to_f, d0], [nt[:x0].to_f, nt[:db].to_f], [x1, nt[:db].to_f]] if nright
        unless whole
        if rr > 1.0 then (0..20).each { |i| a = Math::PI / 2.0 * i / 20.0; xy << [x1 - rr + rr * Math.cos(a), d1 - rr + rr * Math.sin(a)] }
        else xy << [x1, d1]
        end
        if rl > 1.0 then (0..20).each { |i| a = Math::PI / 2.0 * (1.0 + i / 20.0); xy << [x0 + rl + rl * Math.cos(a), d1 - rl + rl * Math.sin(a)] }
        else xy << [x0, d1]
        end
        end
        xy << [x0, nt[:db].to_f] << [nt[:x1].to_f, nt[:db].to_f] if nleft
        pts = xy.map { |x, d| Geom::Point3d.new(x * MM, -d * MM, z0 * MM) }
        f = g.entities.add_face(pts)
        (holes || []).each do |hole|
          hf = g.entities.add_face(hole.map { |x, d| Geom::Point3d.new(x * MM, -d * MM, z0 * MM) })
          hf.erase! if hf && hf.valid?
        end
        f = g.entities.grep(Sketchup::Face).max_by(&:area)
        f.reverse! if f.normal.z < 0
        f.pushpull((z1 - z0) * MM)
        g.entities.grep(Sketchup::Edge).each { |e| e.soft = e.smooth = true if (e.start.position.z - e.end.position.z).abs > 0.01 && e.faces.size == 2 && e.faces[0].normal.angle_between(e.faces[1].normal) < 0.6 }
        seam(g.entities, x0, x1, d1, z0, z1, join) if join
        g.material = m
        g.name = '상판'
        g
      end

      # 코너 이음: 옆 상판이 붙는 자리의 면을 지우고 선을 숨겨서 두 상판이 한 장으로 보이게 한다
      def self.seam(ents, x0, x1, d1, z0, z1, join)
        tol = 0.05 * MM
        on = lambda { |v, t| (v - t * MM).abs < tol }
        (join[:front] || []).each do |a, b|
          a = [a, x0].max; b = [b, x1].min
          next if b - a < 1.0
          [a, b].each do |x|                                   # 구간 끝에서 앞면을 세로로 나눈다 (상판 끝과 같은 자리면 필요 없다)
            next if (x - x0).abs < 0.5 || (x - x1).abs < 0.5
            ents.add_line(Geom::Point3d.new(x * MM, -d1 * MM, z0 * MM), Geom::Point3d.new(x * MM, -d1 * MM, z1 * MM))
          end
          inr = lambda { |p| on.call(p.y, -d1) && p.x > a * MM - tol && p.x < b * MM + tol }
          gone = ents.grep(Sketchup::Face).select { |f| f.normal.y.abs > 0.99 && f.vertices.all? { |v| inr.call(v.position) } }
          ents.erase_entities(gone) unless gone.empty?
          ents.grep(Sketchup::Edge).each do |e|
            next unless inr.call(e.start.position) && inr.call(e.end.position)
            e.hidden = true if (e.start.position.z - e.end.position.z).abs < tol                                  # 가로선(위·아래)은 숨긴다
            e.hidden = true if on.call(e.start.position.x, x0) || on.call(e.start.position.x, x1)                # 상판 끝의 세로선도 (옆 상판 면과 이어진다)
          end
        end
        (join[:ends] || []).each do |side|
          x = side == :l ? x0 : x1
          ine = lambda { |p| on.call(p.x, x) }
          gone = ents.grep(Sketchup::Face).select { |f| f.normal.x.abs > 0.99 && f.vertices.all? { |v| ine.call(v.position) } }
          ents.erase_entities(gone) unless gone.empty?
          ents.grep(Sketchup::Edge).each { |e| e.hidden = true if ine.call(e.start.position) && ine.call(e.end.position) }
        end
      rescue StandardError => er
        DabinFurniture.log("상판 이음 오류: #{er.class}: #{er.message}")
      end

      def self.mat2(model, name, rgb)
        model.materials[name] || model.materials.add(name).tap { |mm| mm.color = Sketchup::Color.new(*rgb) }
      end

      # 싱크볼 (보이는 안쪽만): 둥근 모서리 벽 + 바닥 + 배수구
      # 수전: 소스 보관함의 주방수전을 싱크볼 뒤 상판 위, 볼 좌우 한가운데에 놓는다.
      # 방향은 보관함에서 그 소스에 기억해 둔 방향(Tab 으로 맞춘 것)을 그대로 쓴다. 기억된 것이 없으면 저장된 방향의 뒤(y 큰 쪽)가 벽을 본다.
      # 수전 몸통(가장 높이 올라간 목 부분)의 가로 가운데. 세제통 · 정수 꼭지 같은 부속이 옆에 붙은 소스도 몸통이 싱크볼 가운데에 오게 한다
      def self.faucet_axis_x(d, tr)
        pts = []
        walk = lambda do |ents, t, depth|
          ents.each do |e|
            break if pts.size > 60_000
            if e.is_a?(Sketchup::Edge)
              pts << (t * e.start.position) << (t * e.end.position)
            elsif depth < 6 && (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance))
              walk.call(e.definition.entities, t * e.transformation, depth + 1)
            end
          end
        end
        walk.call(d.entities, tr, 0)
        return nil if pts.empty?
        zs = pts.map { |q| q.z.to_f }
        lim = zs.max - (zs.max - zs.min) * 0.15
        xs = pts.select { |q| q.z.to_f >= lim }.map { |q| q.x.to_f }
        (xs.min + xs.max) / 2.0
      rescue StandardError
        nil
      end

      def self.faucet(ents, model, sk, top_t, name)
        path = File.join(::DabinLibrary.root, Lower::FAUCET_TAB, "#{name}.skp")
        return nil unless File.exist?(path)
        d = begin
          model.definitions.load(path, allow_newer: true)
        rescue ArgumentError
          model.definitions.load(path)
        end
        return nil unless d
        pl = ::DabinLibrary::Place
        back = pl.memo(Lower::FAUCET_TAB, name)['back']
        back = 0 unless back.is_a?(Integer)
        fr = pl.frame(d, Geom::Point3d.new(0, 0, 0), Geom::Vector3d.new(0, -1, 0), back, 0.0)
        xs = fr[:corners].map { |q| q.x.to_f }; ys = fr[:corners].map { |q| q.y.to_f }; zs = fr[:corners].map { |q| q.z.to_f }
        edge = sk[:dcen] - sk[:fam][:d] / 2.0                 # 볼 뒤 끝이 벽에서 떨어진 거리
        behind = [edge - 70.0, 5.0].max                       # 수전 맨 뒤가 벽에서 떨어진 거리 (볼 뒤 끝에서 70 뒤, 벽에는 5 띄움)
        ax = faucet_axis_x(d, fr[:tr]) || (xs.min + xs.max) / 2.0      # 수전 몸통의 가로 가운데 (옆에 딸린 부속 때문에 전체 폭의 가운데와 다를 수 있다)
        shift = Geom::Vector3d.new(sk[:cx] * MM - ax, -behind * MM - ys.max, (sk[:zt] + top_t) * MM - zs.min)
        inst = ents.add_instance(d, Geom::Transformation.translation(shift) * fr[:tr])
        inst.name = name
        inst
      rescue StandardError => er
        DabinFurniture.log("수전 넣기 오류: #{er.class}: #{er.message}")
        nil
      end

      # 싱크볼 실물 모형 (루비 폴더 sink/<id>.skp). 없거나 못 불러오면 nil
      def self.sink_def(model, f)
        tag = "#{f[:id]}_v3"            # 소스를 손보면 번호를 올린다 (전에 불러 둔 옛 소스와 섞이지 않게)
        d = model.definitions.find { |x| x.valid? && x.get_attribute(DICT, 'sink') == tag }
        return d if d
        path = File.join(File.dirname(__FILE__), 'sink', "#{tag}.skp")
        return nil unless File.exist?(path)
        d = begin
          model.definitions.load(path, allow_newer: true)
        rescue ArgumentError
          model.definitions.load(path)
        end
        d.set_attribute(DICT, 'sink', tag) if d
        d
      rescue StandardError => er
        DabinFurniture.log("싱크볼 모형 불러오기 오류: #{er.class}: #{er.message}")
        nil
      end

      def self.sink(ents, model, sk)
        f = sk[:fam]
        # 실물 모형이 있으면 그것을 넣는다: 모형의 기준점은 볼 윗테두리 한가운데, 배수구는 뒤쪽. 윗테두리가 상판 밑면에 붙는다 (언더 설치)
        if f[:lib]                    # 소스 보관함의 싱크볼: 윗테두리 안쪽 구멍의 한가운데가 상판 구멍 한가운데에 오게, 윗테두리가 상판 밑면에 붙게 (언더 설치)
          d = Lower.sink_load(model, f[:lib], f[:path])
          return nil unless d
          tr = Geom::Transformation.translation(Geom::Vector3d.new(-f[:ox] * MM, -f[:oy] * MM, -f[:oz] * MM))
          tr = Geom::Transformation.rotation(ORIGIN, Z_AXIS, Math::PI / 2.0) * tr if f[:rot].to_i == 1
          inst = ents.add_instance(d, Geom::Transformation.translation(Geom::Vector3d.new(sk[:cx] * MM, -sk[:dcen] * MM, sk[:zt] * MM)) * tr)
          inst.name = f[:lib]          # 보관함 이름 그대로 (제안서가 이 이름으로 알아본다)
          inst.set_attribute('DabinLibrary', 'src', "#{Lower::SINK_TAB}/#{f[:lib]}")
          return inst
        end
        d = sink_def(model, f)
        if d
          inst = ents.add_instance(d, Geom::Transformation.translation(Geom::Vector3d.new(sk[:cx] * MM, -sk[:dcen] * MM, sk[:zt] * MM)))
          inst.name = "#{f[:name]} 싱크볼"
          return inst
        end
        g = ents.add_group
        e = g.entities
        st = mat2(model, '백조_엠보 스텐', [203, 205, 208]); dk = mat2(model, '백조_배수구', [150, 153, 157])
        paint = lambda { |fc, mm| (fc.material = mm; fc.back_material = mm) if fc }
        zt = sk[:zt]; zb = zt - f[:h] + 2.0
        ring = Lower.rr(sk[:cx], -sk[:dcen], f[:iw], f[:idp], f[:r])
        top = ring.map { |x, y| Geom::Point3d.new(x * MM, y * MM, zt * MM) }
        bot = ring.map { |x, y| Geom::Point3d.new(x * MM, y * MM, zb * MM) }
        n = top.size
        n.times { |i| j = (i + 1) % n; paint.call(e.add_face(top[i], top[j], bot[j], bot[i]), st) }
        paint.call(e.add_face(bot), st)
        # 배수구: 좌우 가운데, 뒤쪽으로 50
        cx = sk[:cx]; cy = -sk[:dcen] + 50.0; r = f[:drain] / 2.0
        cir = (0...32).map { |i| a = Math::PI * 2 * i / 32; [cx + r * Math.cos(a), cy + r * Math.sin(a)] }
        c1 = cir.map { |x, y| Geom::Point3d.new(x * MM, y * MM, zb * MM) }
        c0 = cir.map { |x, y| Geom::Point3d.new(x * MM, y * MM, (zb - 14.0) * MM) }
        hf = e.add_face(c1)
        hf.erase! if hf && hf.valid?
        32.times { |i| j = (i + 1) % 32; paint.call(e.add_face(c1[i], c1[j], c0[j], c0[i]), st) }
        paint.call(e.add_face(c0), dk)
        e.grep(Sketchup::Edge).each { |ed| ed.soft = ed.smooth = true if (ed.start.position.z - ed.end.position.z).abs > 0.01 }
        g.name = "#{f[:name]} 싱크볼"
        g
      rescue StandardError => er
        DabinFurniture.log("싱크볼 만들기 오류: #{er.class}: #{er.message}")
        nil
      end

      # 로봇청소기 스테이션 + 로봇을 놓는다 (다빈 가전에서 넣은 것과 같게: 클릭하면 돌아다닌다). tr = 가구 기준 좌표, front = 스테이션 앞면을 맞출 선(뒤에서 잰 거리)
      #   LG 설치 가이드: 걸레받이를 잘라 "제품과 전면 단차 맞춤" → 스테이션 앞면을 걸레받이 앞면과 같은 선에 둔다
      def self.robot(model, tr, xc, front, rf, rear = false)
        rmod = ::DabinAppliance::Robo
        door = rmod.door?(rf)
        rmod::Build.station(model, rf, false) if door
        sd = rmod::Build.station(model, rf, door)
        rd = rmod::Build.robot(model, rf)
        back = [front - rf[:sd], 12.0].max
        rt = tr * Geom::Transformation.translation(Geom::Vector3d.new(xc * MM, -back * MM, 0))
        # 거실 쪽 코너장: 스테이션 앞면이 거실 쪽 문 바로 안(front)에 오고, 몸통은 통 안쪽(주방 쪽)으로 들어간다
        rt = tr * Geom::Transformation.translation(Geom::Vector3d.new(xc * MM, -(front + rf[:sd]) * MM, 0)) * Geom::Transformation.rotation(ORIGIN, Z_AXIS, Math::PI) if rear
        st = model.entities.add_instance(sd, rt)
        st.set_attribute('DabinAppliance', 'item', 'robo_station')
        st.set_attribute('DabinAppliance', 'door', 'closed') if door
        st.set_attribute('DabinAppliance', 'robo_fam', rf[:id])
        ri = model.entities.add_instance(rd, rt * Geom::Transformation.translation(Geom::Vector3d.new(0, -rf[:dock] * MM, 0)))
        ri.set_attribute('DabinAppliance', 'item', 'robo')
        ri.set_attribute('DabinAppliance', 'robo_fam', rf[:id])
        ri.set_attribute('DabinAppliance', 'home', st.persistent_id) if st.respond_to?(:persistent_id)
        rmod::Roam.watch(model)
      rescue StandardError => er
        DabinFurniture.log("로봇청소기 넣기 오류: #{er.class}: #{er.message}")
      end

      def self.last; @last; end
      def self.warn; w = @warn; @warn = nil; w; end

      # 코너에서 만난 옆 하부장을 지금 상태(새 장이 생긴 뒤)로 다시 만든다 - 휠라·상판이 양쪽에 맞게 들어가도록
      def self.rebuild(model, g)
        dim = g.get_attribute(DICT, 'dim')
        cfg = begin
          JSON.parse(g.get_attribute(DICT, 'cfg').to_s)
        rescue StandardError
          nil
        end
        return :old unless dim.is_a?(Array) && dim.size == 3 && cfg.is_a?(Hash)
        tw = DabinFurniture.et * g.transformation
        plan = { origin: tw.origin, right: tw.xaxis.normalize, out: tw.yaxis.normalize.reverse, w: dim[0].to_f }
        cn = Lower.sense(model, plan, dim[1].to_f, dim[2].to_f, [g])
        return false if [cn[:l], cn[:r]].inspect == g.get_attribute(DICT, 'csig').to_s
        m = g.material; ly = g.layer
        rbs = Lower.own_robots(model, plan, dim[2].to_f)
        model.entities.erase_entities(rbs) unless rbs.empty?
        build(model, plan, dim[1].to_f, dim[2].to_f, Lower.opts_from(cfg), [g], false)
        ng = @last
        if ng && ng.valid?
          ng.material = m if m && m.valid?
          ng.layer = ly if ly && ly.valid?
        end
        g.erase! if g.valid?
        true
      rescue StandardError => er
        DabinFurniture.log("옆 하부장 다시 만들기 오류: #{er.class}: #{er.message} | #{(er.backtrace || []).first(3).join(' | ')}")
        :error
      end

      # 블룸 탄뎀 언더레일(560H 방식) · 잠금장치 · 나무 서랍통. 모양은 제품 사진을 보고 맞춘 것 (세운 벽 높이 · 관 크기는 어림)
      #   레일 모형의 원점 = 통 옆판 안쪽 면 · 레일 앞 끝 · 레일 바닥. x+ = 통 안쪽, y+ = 뒤쪽
      module Rail
        NAME = '블룸 탄뎀 언더레일'.freeze unless const_defined?(:NAME)
        remove_const(:RV) if const_defined?(:RV)
        RV = 3
        remove_const(:MATS) if const_defined?(:MATS)
        MATS = { s: ['블룸 레일 은색', [197, 203, 210]], g: ['블룸 레일 회색', [111, 119, 128]], o: ['블룸 주황', [240, 138, 36]], k: ['블룸 레일 구멍', [78, 84, 92]] }.freeze

        def self.shapes(key, nl)
          case key
          when '통쪽'          # 통 옆판에 붙는 쪽: 세운 벽(나사 구멍 8개 묶음) + 바닥(긴 구멍) + 안쪽 낮은 턱 + 앞 멈춤 핀 · 회색 물림쇠 + 뒤 마개
            hs = []
            ([22.0, 34.0, 46.0, 58.0] + [0.0, 12.0, 24.0, 36.0].map { |q| (nl / 2.0).round + q }).each { |y| [31.0, 39.0].each { |z| hs << [1.6, y - 2.2, z - 1.6, 1.8, y + 2.2, z + 1.6] } }
            [0.22, 0.5, 0.78].each { |f| hs << [26.0, nl * f - 14.0, -0.2, 34.0, nl * f + 14.0, 0.0] }                     # 바닥의 긴 구멍 (밑에서 보인다)
            [[:s, [[0.0, 0.0, 0.0, 1.6, nl, 45.0], [0.0, 0.0, 43.4, 4.0, nl, 45.0], [1.6, 0.0, 0.0, 46.0, nl, 1.6], [44.4, 0.0, 1.6, 46.0, nl, 9.0], [14.0, 30.0, 1.6, 15.6, nl - 12.0, 7.0],
                   [4.0, 4.0, 1.6, 10.0, 10.0, 12.0], [4.0, 15.0, 1.6, 10.0, 21.0, 12.0]]],
             [:g, [[3.0, 28.0, 1.6, 13.0, 58.0, 13.0], [1.6, nl - 12.0, 1.6, 46.0, nl + 3.0, 30.0], [3.0, nl * 0.3, 1.6, 13.0, nl * 0.62, 17.0], [5.0, nl * 0.62, 1.6, 11.0, nl * 0.74, 11.0], [4.0, nl * 0.34, 17.0, 12.0, nl * 0.4, 20.0], [4.0, nl * 0.5, 17.0, 12.0, nl * 0.56, 20.0]],
              [[[[3.0, 58.0], [13.0, 58.0], [9.0, 72.0], [3.0, 72.0]], 1.6, 9.0], [[[3.0, nl * 0.3 - 16.0], [13.0, nl * 0.3 - 16.0], [13.0, nl * 0.3], [3.0, nl * 0.3]], 1.6, 9.0]]],
             [:k, hs]]
          when '가운데' then [[:s, [[24.0, 2.0, 8.0, 40.0, nl - 2.0, 10.0], [24.0, 2.0, 10.0, 26.0, nl - 2.0, 22.0], [38.0, 2.0, 10.0, 40.0, nl - 2.0, 22.0], [24.0, 2.0, 22.0, 40.0, nl - 2.0, 24.0]]]]
          when '서랍쪽'        # 서랍 밑에 얹히는 쪽: 위판 + 양옆 내린 날(ㄷ자 관) + 앞 끝 단 + 옆면 구멍 묶음 + 뒤 회색 플라스틱 · 걸이
            hs = []
            [70.0, (nl * 0.55).round].each { |y0| [0.0, 11.0, 22.0].each { |dy| [13.0, 20.0].each { |z| hs << [43.0, y0 + dy - 2.0, z - 1.5, 43.2, y0 + dy + 2.0, z + 1.5] } } }
            [[:s, [[21.0, 26.0, 25.2, 43.0, nl - 10.0, 27.0], [21.0, 26.0, 7.0, 22.6, nl - 10.0, 25.2], [41.4, 26.0, 7.0, 43.0, nl - 10.0, 25.2],
                   [24.0, 8.0, 23.4, 40.0, 26.0, 25.2], [24.0, 8.0, 9.0, 25.4, 26.0, 23.4], [38.6, 8.0, 9.0, 40.0, 26.0, 23.4], [29.0, nl - 8.0, 29.0, 35.0, nl - 3.0, 40.0]]],
             [:g, [[22.0, nl - 10.0, 5.0, 42.0, nl - 1.0, 29.0], [27.0, 10.0, 19.0, 37.0, 24.0, 23.4]]],
             [:k, hs]]
          else                 # 잠금장치: 구멍 뚫린 회색 틀 + 길쭉한 주황 손잡이 (뒤로 갈수록 좁아진다) · 서랍 밑판 앞쪽 밑
            hs = []
            [8.0, 22.0, 36.0, 50.0].each { |y| [48.0, 57.0].each { |x| hs << [x, y, 20.8, x + 6.0, y + 9.0, 21.0] } }
            [[:g, [[46.0, 0.0, 21.0, 86.0, 66.0, 27.0], [46.0, 66.0, 23.0, 54.0, 76.0, 27.0], [78.0, 66.0, 23.0, 86.0, 76.0, 27.0], [46.0, 0.0, 9.0, 50.0, 40.0, 21.0]]],
             [:o, [], [[[[56.0, -4.0], [84.0, -4.0], [86.0, 24.0], [80.0, 58.0], [74.0, 96.0], [66.0, 96.0], [60.0, 58.0], [54.0, 24.0]], 13.0, 20.0], [[[58.0, -4.0], [82.0, -4.0], [83.0, 14.0], [57.0, 14.0]], 7.0, 13.0]]],
             [:s, [[64.0, 30.0, 10.0, 76.0, 48.0, 13.0]]],
             [:k, hs]]
          end
        end

        # 위에서 본 테두리(pts)를 z0 ~ z1 로 세운 기둥 (비스듬한 변이 있는 모양)
        def self.add_prism(mesh, pts, z0, z1, k)
          a = pts.map { |x, y| Geom::Point3d.new(x * k, y * k, z0 * k) }
          b = pts.map { |x, y| Geom::Point3d.new(x * k, y * k, z1 * k) }
          n = pts.size
          n.times { |i| q = (i + 1) % n; mesh.add_polygon(a[i], a[q], b[q], b[i]) }
          mesh.add_polygon(*a.reverse)
          mesh.add_polygon(*b)
        end

        def self.add_box(mesh, b, k)
          x0, y0, z0, x1, y1, z1 = b
          p = [[x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0], [x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]].map { |q| Geom::Point3d.new(q[0] * k, q[1] * k, q[2] * k) }
          [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]].each { |f| mesh.add_polygon(p[f[0]], p[f[1]], p[f[2]], p[f[3]]) }
        end

        # 자세한 레일 모형 자료 (경첩과 같은 방식: 점 · 삼각형 · 재질). 한 번만 읽어 둔다
        def self.data
          f = File.join(File.dirname(__FILE__), 'rail', 'blum_tandem.json')
          return nil unless File.exist?(f)
          @jd = nil unless @jmt == File.mtime(f)
          @jmt = File.mtime(f)
          @jd ||= JSON.parse(File.read(f, encoding: 'UTF-8'))
        rescue StandardError => er
          DabinFurniture.log("레일 모형 읽기 오류: #{er.class}: #{er.message}")
          nil
        end

        def self.from_json(model, d, pk)
          j = data
          pd = j && j['parts'][pk]
          return false unless pd
          big = 100.0                                  # 아주 작은 면을 빼먹지 않게 100배로 만든 뒤 제 크기로 줄인다 (경첩과 같다)
          pts = pd['pts'].each_slice(3).map { |x, y, z| Geom::Point3d.new(x * MM * big, y * MM * big, z * MM * big) }
          by = Hash.new { |h, q| h[q] = [] }
          pd['tris'].each_slice(4) { |a, b, c, mi| by[mi] << [a, b, c] }
          by.each do |mi, ts|
            mn, rgb = j['mats'][mi]
            m = model.materials[mn] || model.materials.add(mn)
            m.color = Sketchup::Color.new(*rgb)
            mesh = Geom::PolygonMesh.new(ts.size * 3, ts.size)
            ts.each { |a, b, c| mesh.add_polygon(pts[a], pts[b], pts[c]) }
            d.entities.add_faces_from_mesh(mesh, 0, m, m)
          end
          kill = []                                    # 쓸데없는 선 정리: 같은 평면의 선은 지우고, 둥근 면의 선은 부드럽게 숨긴다
          d.entities.grep(Sketchup::Edge).each do |e|
            fs = e.faces
            next unless fs.size == 2
            dot = (fs[0].normal % fs[1].normal).abs
            flat = dot > 0.99995 && fs[0].material == fs[1].material && fs[1].vertices.all? { |v| v.position.distance_to_plane(fs[0].plane).abs < 0.001 }
            if flat then kill << e
            elsif dot > 0.76 then e.soft = true; e.smooth = true
            end
          end
          d.entities.erase_entities(kill) unless kill.empty?
          d.entities.transform_entities(Geom::Transformation.scaling(1.0 / big), d.entities.to_a)
          true
        rescue StandardError => er
          DabinFurniture.log("레일 모형 만들기 오류: #{er.class}: #{er.message}")
          d.entities.clear! if d.valid? && d.entities.size.positive?
          false
        end

        # 부품 하나의 정의: 모델에 한 번만 만들고 서랍마다 불러 쓴다 (가볍게)
        def self.defn(model, key, nl)
          nm = key == '잠금장치' ? '블룸 탄뎀 잠금장치' : "#{NAME} #{nl.round} #{key}"
          d = model.definitions[nm]
          return d if d && d.entities.size.positive? && d.get_attribute(DICT, 'rv').to_i == RV
          d ||= model.definitions.add(nm)
          d.entities.clear! if d.entities.size.positive?
          d.set_attribute(DICT, 'rv', RV)
          return d if from_json(model, d, key == '잠금장치' ? key : "#{key}_#{nl.round}")      # 자세한 모형 (rail/blum_tandem.json) — 없으면 아래의 간단한 모형으로
          big = 10.0                                   # 작은 면을 빼먹지 않게 크게 만든 뒤 제 크기로 줄인다 (경첩과 같은 방식)
          shapes(key, nl.to_f).each do |mk, boxes, prisms|
            mn, rgb = MATS[mk]
            m = model.materials[mn] || model.materials.add(mn)
            m.color = Sketchup::Color.new(*rgb)
            mesh = Geom::PolygonMesh.new
            boxes.each { |b| add_box(mesh, b, MM * big) }
            (prisms || []).each { |pts, z0, z1| add_prism(mesh, pts, z0, z1, MM * big) }
            d.entities.add_faces_from_mesh(mesh, 0, m, m)
          end
          d.entities.transform_entities(Geom::Transformation.scaling(1.0 / big), d.entities.to_a)
          d
        end

        # 서랍마다: 나무 서랍통(한 묶음) + 좌우 레일 + 잠금장치. 서랍 앞판에는 열리는 거리를 적어 둔다 (문 열기 버튼으로 누르면 빠진다)
        def self.drawers(model, g, list, df)
          dc = df - DT - BUMP
          list.each do |q|
            nl = [600.0, 550.0, 500.0, 450.0, 400.0, 350.0, 300.0, 250.0].find { |n| n + 3.0 <= dc - BACK - 5.0 - q[:bk].to_f }
            next unless nl
            front = g.entities.grep(Sketchup::Group).find { |x| x.name == q[:name] }
            iw = q[:b] - q[:a]
            next unless front && iw >= 200.0
            zs = [q[:z0] + 36.0, q[:base] + 16.0].max                      # 서랍 옆판 아래 끝 (레일 바닥은 그보다 14 아래 — 서랍 사이 목찬넬 턱 위로)
            hb = [q[:z1] - zs - (q[:low] ? 85.0 : 35.0), 200.0].min       # 서랍통 높이 (인덕션 밑 서랍은 낮게)
            hb = [q[:ztop] - zs, 200.0].min if q[:ztop]                   # 인덕션 밑 서랍: 상판 윗면에서 80 아래까지 (인덕션 매립 깊이 65~75 + 여유) — 얕아도 서랍으로 쓴다
            inner = q[:inner] && q[:z1] - q[:z0] >= 290.0 && nl >= 300.0   # 2단 서랍장의 윗서랍: 그 위에 속서랍(수저 보관함)을 둔다
            hb = [hb, 130.0].min if inner
            next if hb < 45.0
            x0 = q[:a] + 5.0; x1 = q[:b] - 5.0; d1 = df - DT; d0 = d1 - (nl - 10.0); st = 15.0
            bg = g.entities.add_group
            bg.name = "#{q[:name]} 통"
            bg.material = mat2(model, '다빈_가구_속서랍 통', [236, 236, 232])          # 서랍통은 가구 안쪽이다: 제 색을 줘서 겉을 칠할 때 따라 칠해지지 않게 한다
            mesh = Geom::PolygonMesh.new
            [[x0, d0, zs, x0 + st, d1, zs + hb], [x1 - st, d0, zs, x1, d1, zs + hb],                                   # 옆판 둘
             [x0 + st, d1 - st, zs + 13.0, x1 - st, d1, zs + hb], [x0 + st, d0, zs + 13.0, x1 - st, d0 + st, zs + hb - 20.0],   # 앞판 · 뒤판
             [x0 + st, d0 + st, zs + 13.0, x1 - st, d1 - st, zs + 21.0]].each do |b|                                    # 밑판 (옆판 아래 끝에서 13 올림)
              add_box(mesh, [b[0], -b[4], b[2], b[3], -b[1], b[5]], MM)
            end
            bg.entities.add_faces_from_mesh(mesh, 0, nil, nil)
            zr = (zs - 14.0) * MM; yr = -(dc - 3.0) * MM
            [[q[:a], 1, '좌'], [q[:b], -1, '우']].each do |x, sg, side|
              t = Geom::Transformation.translation(Geom::Vector3d.new(x * MM, yr, zr))
              t *= Geom::Transformation.scaling(-1.0, 1.0, 1.0) if sg.negative?
              i = g.entities.add_instance(defn(model, '통쪽', nl), t); i.name = "#{NAME} #{side}"
              i = g.entities.add_instance(defn(model, '가운데', nl), t); i.name = "#{q[:name]} 레일 가운데 #{side}"; i.set_attribute(DICT, 'slh', 1)
              i = g.entities.add_instance(defn(model, '서랍쪽', nl), t); i.name = "#{q[:name]} 레일 #{side}"
              i = g.entities.add_instance(defn(model, '잠금장치', nl), t); i.name = "#{q[:name]} 잠금장치 #{side}"
            end
            front.set_attribute(DICT, 'sl', { 'd' => nl - 40.0 }.to_json)
            front.set_attribute(DICT, 'open', 0.0)
            inner_drawer(model, g, q, nl, dc, zs + hb) if inner
          end
        end

        # 언더레일 한 쌍만 다는 것 (밥솥 레일 선반): 움직이는 부품의 이름들을 돌려준다
        def self.pair(model, g, q, df)
          dc = df - DT - BUMP
          nl = [500.0, 450.0, 400.0, 350.0, 300.0, 250.0].find { |n| n + 3.0 <= dc - BACK - 45.0 - q[:bk].to_f }
          return [] unless nl
          names = []
          [[q[:a], 1, '좌'], [q[:b], -1, '우']].each do |x, sg, side|
            t = Geom::Transformation.translation(Geom::Vector3d.new(x * MM, -(dc - 3.0) * MM, q[:z] * MM))
            t *= Geom::Transformation.scaling(-1.0, 1.0, 1.0) if sg.negative?
            i = g.entities.add_instance(defn(model, '통쪽', nl), t); i.name = "#{NAME} #{side}"
            i = g.entities.add_instance(defn(model, '가운데', nl), t); i.name = "#{q[:tag]} 레일 가운데 #{side}"; i.set_attribute(DICT, 'slh', 1); names << i.name
            i = g.entities.add_instance(defn(model, '서랍쪽', nl), t); i.name = "#{q[:tag]} 레일 #{side}"; names << i.name
          end
          names
        rescue StandardError => er
          DabinFurniture.log("언더레일 달기 오류: #{er.class}: #{er.message}")
          []
        end

        # 속서랍: 윗서랍 앞판 뒤에 숨는 낮은 서랍 (낮은 나무 앞판 + 서랍통 + 수저 보관함 + 따로 다는 언더레일 한 쌍). 윗서랍을 뺀 뒤 속서랍 앞판을 누르면 따로 빠진다
        def self.inner_drawer(model, g, q, nl, dc, ztop)
          nm = q[:name].sub(/ 서랍 \d+\z/, '') + ' 속서랍'
          zi = ztop + 34.0; hi = 60.0; st = 15.0
          nli = nl - 50.0
          return if zi + hi + 22.0 > q[:z1] - 8.0
          x0 = q[:a] + 5.0; x1 = q[:b] - 5.0
          d1 = dc - 1.0; df1 = d1 - st                  # 속서랍 앞판: 윗서랍 앞판 바로 뒤 (통 앞에서 1 안쪽)
          d0 = df1 - (nli - 10.0)
          fg = g.entities.add_group
          fg.name = nm
          fg.material = mat2(model, '다빈_가구_속서랍 통', [236, 236, 232])
          mesh = Geom::PolygonMesh.new
          add_box(mesh, [x0, -d1, zi - 12.0, x1, -df1, zi + hi + 22.0], MM)
          fg.entities.add_faces_from_mesh(mesh, 0, nil, nil)
          bg = g.entities.add_group
          bg.name = "#{nm} 통"
          bg.material = mat2(model, '다빈_가구_속서랍 통', [236, 236, 232])
          mesh = Geom::PolygonMesh.new
          [[x0, d0, zi, x0 + st, df1, zi + hi], [x1 - st, d0, zi, x1, df1, zi + hi], [x0 + st, d0, zi + 13.0, x1 - st, d0 + st, zi + hi - 10.0],
           [x0 + st, d0 + st, zi + 13.0, x1 - st, df1, zi + 21.0]].each { |b| add_box(mesh, [b[0], -b[4], b[2], b[3], -b[1], b[5]], MM) }
          bg.entities.add_faces_from_mesh(mesh, 0, nil, nil)
          # 수저 보관함 (블룸 오르가라인 방식): 앞뒤로 길게 난 칸이 나란히 — 칸 사이 벽은 스테인리스, 칸 속 가로 칸막이와 바닥은 회색
          tg = g.entities.add_group
          tg.name = "#{nm} 수저 보관함"
          mk = lambda { |mn, rgb| m = model.materials[mn] || model.materials.add(mn); m.color = Sketchup::Color.new(*rgb); m }
          gm = mk.call('수저 보관함 회색', [150, 157, 166]); sm = mk.call('수저 보관함 스테인리스', [206, 210, 215])
          ta = x0 + st + 2.0; tb = x1 - st - 2.0; t0 = d0 + st + 2.0; t1 = df1 - 2.0; tz = zi + 21.0; wt = 2.0
          lanes = [[((tb - ta) / 95.0).round, 2].max, 8].min
          lw = (tb - ta) / lanes
          gb = [[ta, t0, tz, tb, t1, tz + 2.0]]; sp = []; gp = []          # sp · gp = 옆에서 본 모양(앞뒤 d, 높이 z)을 가로로 세운 것
          wall = [[t0, tz + 2.0], [t1, tz + 2.0], [t1, tz + 14.0], [t1 - 26.0, tz + 36.0], [t0 + 26.0, tz + 36.0], [t0, tz + 14.0]]      # 칸 사이 벽: 앞뒤 끝이 비스듬히 내려간다
          (0..lanes).each { |c| xx = [[ta + lw * c - wt / 2.0, ta].max, tb - wt].min; sp << [xx, xx + wt, wall] }
          ends = lambda { |d, hgt| [[d - 3.5, tz + 2.0], [d + 3.5, tz + 2.0], [d + 1.0, tz + hgt], [d - 1.0, tz + hgt]] }                  # 가로 칸막이: 위로 갈수록 얇아진다
          gp << [ta, tb, ends.call(t0 + 3.5, 14.0)] << [ta, tb, ends.call(t1 - 3.5, 14.0)]
          cuts = [[0.5], [0.34, 0.7], [0.6], [0.28], [0.45, 0.78], [0.66], [0.38], [0.55]]                                               # 칸마다 가로 칸막이 자리 (서로 엇갈리게)
          lanes.times do |c|
            cuts[c % cuts.size].each { |f| gp << [ta + lw * c + wt / 2.0, ta + lw * (c + 1) - wt / 2.0, ends.call(t0 + (t1 - t0) * f, 26.0)] }
          end
          [[gb, gp, gm], [[], sp, sm]].each do |bxs, prs, m|
            mesh = Geom::PolygonMesh.new
            bxs.each { |b| add_box(mesh, [b[0], -b[4], b[2], b[3], -b[1], b[5]], MM) }
            prs.each do |xa2, xb2, pts|
              pa = pts.map { |d, z| Geom::Point3d.new(xa2 * MM, -d * MM, z * MM) }; pb = pts.map { |d, z| Geom::Point3d.new(xb2 * MM, -d * MM, z * MM) }
              n = pts.size
              n.times { |k| q2 = (k + 1) % n; mesh.add_polygon(pa[k], pa[q2], pb[q2], pb[k]) }
              mesh.add_polygon(*pa.reverse)
              mesh.add_polygon(*pb)
            end
            tg.entities.add_faces_from_mesh(mesh, 0, m, m)
          end
          zr = (zi - 14.0) * MM; yr = -(dc - 21.0) * MM
          [[q[:a], 1, '좌'], [q[:b], -1, '우']].each do |x, sg, side|
            t = Geom::Transformation.translation(Geom::Vector3d.new(x * MM, yr, zr))
            t *= Geom::Transformation.scaling(-1.0, 1.0, 1.0) if sg.negative?
            i = g.entities.add_instance(defn(model, '통쪽', nli), t); i.name = "#{NAME} 속 #{side}"
            i = g.entities.add_instance(defn(model, '가운데', nli), t); i.name = "#{nm} 레일 가운데 #{side}"; i.set_attribute(DICT, 'slh', 1)
            i = g.entities.add_instance(defn(model, '서랍쪽', nli), t); i.name = "#{nm} 레일 #{side}"
          end
          fg.set_attribute(DICT, 'sl', { 'd' => nli - 40.0 }.to_json)
          fg.set_attribute(DICT, 'open', 0.0)
        rescue StandardError => er
          DabinFurniture.log("속서랍 넣기 오류: #{er.class}: #{er.message}")
        end
      end

      # 하부장 철물: 블룸 팁온(푸시 · 매립) + 캐치 판 · 싱크대 다리발 · 망장 인출망. 모양은 제품 사진을 보고 맞춘 것 (치수는 어림)
      module Hard
        remove_const(:HV) if const_defined?(:HV)
        HV = 1

        def self.mat(model, nm, rgb)
          m = model.materials[nm] || model.materials.add(nm)
          m.color = Sketchup::Color.new(*rgb)
          m
        end

        # 둥근 기둥 (axis = :z 세로 · :y 앞뒤). c1 · c2 = 가운데의 나머지 두 좌표, a0 ~ a1 = 축 방향 범위
        def self.cyl(mesh, c1, c2, a0, a1, r, k, axis = :z, n = 20)
          ring = lambda do |a|
            (0...n).map do |i|
              t = 2.0 * Math::PI * i / n
              u = c1 + r * Math.cos(t); v = c2 + r * Math.sin(t)
              axis == :z ? Geom::Point3d.new(u * k, v * k, a * k) : Geom::Point3d.new(u * k, a * k, v * k)
            end
          end
          p0 = ring.call(a0); p1 = ring.call(a1)
          n.times { |i| j = (i + 1) % n; mesh.add_polygon(p0[i], p0[j], p1[j], p1[i]) }
          mesh.add_polygon(*p0.reverse)
          mesh.add_polygon(*p1)
        end

        def self.defn(model, nm)
          d = model.definitions[nm]
          return d if d && d.entities.size.positive? && d.get_attribute(DICT, 'hv2').to_i == HV
          d ||= model.definitions.add(nm)
          d.entities.clear! if d.entities.size.positive?
          d.set_attribute(DICT, 'hv2', HV)
          big = 10.0
          yield(d, MM * big)
          d.entities.transform_entities(Geom::Transformation.scaling(1.0 / big), d.entities.to_a)
          d
        end

        # 싱크대 다리발 (검은 플라스틱 조절발): 위 네모 받침 + 둥근 몸통 + 아래 넓은 발. 원점 = 바닥 가운데
        def self.leg_def(model, h)
          defn(model, "싱크대 다리발 #{h.round}") do |d, k|
            m = mat(model, '다리발 검정', [40, 42, 46])
            mesh = Geom::PolygonMesh.new
            Rail.add_box(mesh, [-32.0, -32.0, h - 5.0, 32.0, 32.0, h], k)
            d.entities.add_faces_from_mesh(mesh, 0, m, m)
            mesh = Geom::PolygonMesh.new
            cyl(mesh, 0.0, 0.0, 0.0, 6.0, 33.0, k)
            cyl(mesh, 0.0, 0.0, 6.0, 30.0, 27.0, k)
            cyl(mesh, 0.0, 0.0, 30.0, h - 18.0, 21.0, k)
            cyl(mesh, 0.0, 0.0, h - 18.0, h - 5.0, 27.0, k)
            d.entities.add_faces_from_mesh(mesh, 12, m, m)
          end
        end

        # 밑판마다 다리발 (문장 · 서랍장 · 멍장 · 거실 쪽 코너장 모두): 밑판 아래 네 귀, 좁은 통은 앞뒤 둘. 걸레받이가 없는(바닥에 붙은) 통에는 넣지 않는다
        def self.legs(model, g, parts, _o, _dc)
          return if parts.nil?
          parts.each do |q|
            next unless q[1] == :body && q[0].to_s.end_with?('밑판') && q[6].to_f >= 60.0 && q[6].to_f <= 300.0
            w = q[3] - q[2]; dp = q[5] - q[4]
            next if w < 60.0 || dp < 120.0
            ld = leg_def(model, q[6].to_f)
            xs = w >= 300.0 ? [q[2] + 50.0, q[3] - 50.0] : [(q[2] + q[3]) / 2.0]
            ds = dp >= 250.0 ? [q[4] + 70.0, q[5] - 70.0] : [(q[4] + q[5]) / 2.0]
            xs.each do |x|
              ds.each do |dv|
                i = g.entities.add_instance(ld, Geom::Transformation.translation(Geom::Vector3d.new(x * MM, -dv * MM, 0)))
                i.name = '다리발'
              end
            end
          end
        rescue StandardError => er
          DabinFurniture.log("다리발 넣기 오류: #{er.class}: #{er.message}")
        end

        # 블룸 팁온 (짧은 것 · 매립): 상판 밑 앞 보강목에 지름 10 구멍을 뚫고 넣는다. 원점 = 마구리 면의 구멍 가운데, y+ = 뒤(구멍 속)
        def self.tipon_def(model)
          defn(model, '블룸 팁온 (매립)') do |d, k|
            m = mat(model, '블룸 팁온 회색', [78, 86, 96])
            mesh = Geom::PolygonMesh.new
            cyl(mesh, 0.0, 0.0, 0.0, 50.0, 4.9, k, :y)          # 몸통 (구멍 속)
            cyl(mesh, 0.0, 0.0, -0.5, 0.0, 5.6, k, :y)          # 앞 테
            cyl(mesh, 0.0, 0.0, -1.9, -0.5, 3.2, k, :y)         # 누름 핀 (끝에 자석)
            d.entities.add_faces_from_mesh(mesh, 12, m, m)
          end
        end

        def self.catch_def(model)
          defn(model, '블룸 팁온 캐치 판') do |d, k|
            m = mat(model, '블룸 캐치 은색', [206, 210, 214])
            mesh = Geom::PolygonMesh.new
            Rail.add_box(mesh, [-8.5, 0.0, -10.0, 8.5, 0.6, 10.0], k)
            d.entities.add_faces_from_mesh(mesh, 0, m, m)
          end
        end

        def self.pushes(model, g, list)
          td = tipon_def(model)          # (문 뒤의 자석 쇠판은 넣지 않는다)
          list.each do |q|
            turn = q[:rear] ? Geom::Transformation.rotation(ORIGIN, Z_AXIS, Math::PI) : Geom::Transformation.new      # 뒤를 보는 장(거실 쪽 코너장)은 반 바퀴 돌려서
            i = g.entities.add_instance(td, Geom::Transformation.translation(Geom::Vector3d.new(q[:x] * MM, -q[:d] * MM, q[:z] * MM)) * turn)
            i.name = '블룸 팁온'
          end
        rescue StandardError => er
          DabinFurniture.log("팁온 넣기 오류: #{er.class}: #{er.message}")
        end

        # 모서리를 둥글린 네모 (위에서 본 테두리)
        def self.rrect(x0, y0, x1, y1, r, seg = 4)
          r = [r, (x1 - x0) / 2.0 - 0.1, (y1 - y0) / 2.0 - 0.1].min
          pts = []
          [[x1 - r, y1 - r, 0.0], [x0 + r, y1 - r, 90.0], [x0 + r, y0 + r, 180.0], [x1 - r, y0 + r, 270.0]].each do |cx, cy, a0|
            (0..seg).each { |q| a = (a0 + 90.0 * q / seg) * Math::PI / 180.0; pts << [cx + r * Math.cos(a), cy + r * Math.sin(a)] }
          end
          pts
        end

        # 테두리(pts)를 한 방향으로 세운 기둥. axis :z = (x, 앞뒤 d) 테두리를 높이 a0 ~ a1 로 · :d = (x, z) 테두리를 앞뒤 a0 ~ a1 로
        def self.prism(mesh, pts, a0, a1, axis, k)
          mk = axis == :z ? lambda { |u, v, a| Geom::Point3d.new(u * k, -v * k, a * k) } : lambda { |u, v, a| Geom::Point3d.new(u * k, -a * k, v * k) }
          pa = pts.map { |u, v| mk.call(u, v, a0) }; pb = pts.map { |u, v| mk.call(u, v, a1) }
          n = pts.size
          n.times { |q| w = (q + 1) % n; mesh.add_polygon(pa[q], pa[w], pb[w], pb[q]) }
          mesh.add_polygon(*pa.reverse)
          mesh.add_polygon(*pb)
        end

        # 망장 인출망 (다크그레이 + 유리 옆판의 시스템 양념망장 모양): 앞판에 붙는 틀 + 둥근 모서리 선반 2단(양옆 유리 · 앞뒤 둥근 막이) + 아래 언더레일 + 위 길잡이.
        #   앞판을 누르면 선반째 빠진다
        def self.mangs(model, g, list, df)
          dc = df - DT - BUMP
          dm = mat(model, '인출망 다크그레이', [62, 65, 70]); sm = mat(model, '블룸 레일 은색', [197, 203, 210])
          gm = mat(model, '인출망 유리', [170, 190, 200]); gm.alpha = 0.38
          list.each do |q|
            nl = [500.0, 450.0, 400.0, 350.0, 300.0].find { |n| n + 3.0 <= dc - BACK - 20.0 - q[:bk].to_f }
            next unless nl
            front = g.entities.grep(Sketchup::Group).find { |x| x.name == q[:name] }
            iw = q[:b] - q[:a]
            next unless front && iw >= 90.0
            xa = q[:a] + 10.0; xb = q[:b] - 10.0; cx = (xa + xb) / 2.0
            d1 = df - DT - 5.0; d0 = d1 - (nl - 25.0)                     # 선반의 앞 끝(앞판 틀 뒤) · 뒤 끝
            zb = q[:base] + 34.0; zt2 = q[:z1] - 70.0
            zs = [zb + 30.0, zb + (zt2 - zb) * 0.52]
            bg = g.entities.add_group
            bg.name = "#{q[:name]} 인출망"
            mesh = Geom::PolygonMesh.new                                   # 다크그레이: 틀 · 선반 바닥 · 앞뒤 막이 · 유리 위 테
            [[xa, d1, zb, xa + 14.0, d1 + 5.0, zt2], [xb - 14.0, d1, zb, xb, d1 + 5.0, zt2], [xa + 14.0, d1, zt2 - 14.0, xb - 14.0, d1 + 5.0, zt2], [xa + 14.0, d1, zb, xb - 14.0, d1 + 5.0, zb + 14.0],
             [cx - 7.0, d0 - 4.0, zs[0], cx + 7.0, d0, zs[1] + 66.0],                                             # 뒤에서 두 선반을 잇는 세로대
             [cx - 17.0, d0, q[:base] + 22.0, cx + 17.0, d1, q[:base] + 30.0], [cx - 8.0, d0, zt2 + 6.0, cx + 8.0, d1, zt2 + 12.0]].each do |b|
              Rail.add_box(mesh, [b[0], -b[4], b[2], b[3], -b[1], b[5]], MM)
            end
            glass = Geom::PolygonMesh.new
            zs.each do |z|
              prism(mesh, rrect(xa, d0, xb, d1, 12.0), z, z + 6.0, :z, MM)                                         # 바닥 (모서리 둥글게)
              ep = rrect(xa, z + 6.0 - 12.0, xb, z + 66.0, 12.0).select { |_x, zz| zz >= z + 5.9 }               # 앞뒤 막이: 위 모서리만 둥글게
              ep = [[xb, z + 6.0]] + ep + [[xa, z + 6.0]]
              prism(mesh, ep, d0, d0 + 4.0, :d, MM)
              prism(mesh, ep, d1 - 4.0, d1, :d, MM)
              [[xa, xa + 5.0], [xb - 5.0, xb]].each do |u0, u1|
                Rail.add_box(glass, [u0 + 0.5, -(d1 - 4.0), z + 6.0, u1 - 0.5, -(d0 + 4.0), z + 60.0], MM)          # 유리 옆판
                Rail.add_box(mesh, [u0, -(d1 - 4.0), z + 60.0, u1, -(d0 + 4.0), z + 66.0], MM)                    # 유리 위 테
              end
            end
            bg.entities.add_faces_from_mesh(mesh, 12, dm, dm)
            bg.entities.add_faces_from_mesh(glass, 0, gm, gm)
            rg = g.entities.add_group                                                       # 통에 붙어 있는 레일 (안 움직임)
            rg.name = '망장 레일'
            mesh = Geom::PolygonMesh.new
            [[cx - 22.0, dc - 3.0 - nl, q[:base] + 1.0, cx + 22.0, dc - 3.0, q[:base] + 21.0], [cx - 12.0, dc - 3.0 - nl, zt2 + 13.0, cx + 12.0, dc - 3.0, zt2 + 25.0]].each { |b| Rail.add_box(mesh, [b[0], -b[4], b[2], b[3], -b[1], b[5]], MM) }
            rg.entities.add_faces_from_mesh(mesh, 0, sm, sm)
            front.set_attribute(DICT, 'sl', { 'd' => nl - 60.0 }.to_json)
            front.set_attribute(DICT, 'open', 0.0)
          end
        rescue StandardError => er
          DabinFurniture.log("망장 인출망 넣기 오류: #{er.class}: #{er.message}")
        end
      end

      # 경첩 쇠를 달지 않은 문(거실 쪽에서 여는 문 · 옆판이 없는 코너장 문)도 문 열기 버튼으로 여닫게, 도는 축을 적어 둔다
      #   두 짝이면 바깥쪽 끝이 축, 한 짝이면 (그 문을 마주 보고) 왼쪽 끝이 축. 축 자리는 경첩 달린 문과 같다 (문 끝에서 7.5 · 문 안쪽 면에서 바깥으로 10.5)
      def self.swings(g, parts, dd)
        sw = defined?(DabinFurniture::Upper::Swing) ? DabinFurniture::Upper::Swing : nil
        return unless sw && sw.respond_to?(:mates)
        doors = parts.select { |q| q[1] == :door && q[0].to_s =~ / 문 \d+\z/ }
        doors.each do |q|
          dg = g.entities.grep(Sketchup::Group).find { |x| x.name == q[0] }
          next if dg.nil? || dg.get_attribute(DICT, 'sw') || q[3] - q[2] < 80.0
          pre = q[0].to_s.sub(/ \d+\z/, ' ')
          grp = doors.select { |d| d[0].to_s.start_with?(pre) }.sort_by { |d| d[2] }
          rear = (q[4] + q[5]) / 2.0 < dd / 2.0
          lowx = grp.size >= 2 ? grp.first.equal?(q) : !rear          # 축이 x 가 작은 쪽 끝인가 (뒤를 보는 한 짝 문은 마주 볼 때의 왼쪽 = x 가 큰 쪽)
          lowx = grp.index { |d| d.equal?(q) } < grp.size / 2.0 if grp.size > 2
          dg.set_attribute(DICT, 'sw', { 'sg' => (lowx ? 1 : -1) * (rear ? -1 : 1), 'px' => (lowx ? q[2] + 7.5 : q[3] - 7.5), 'py' => (rear ? q[5] - 10.5 : q[4] + 10.5), 'max' => 90.0, 'c' => 1 }.to_json)
          dg.set_attribute(DICT, 'open', 0.0)
          sw.mates(g, dg).each { |e| e.set_attribute(DICT, 'sw0', e.transformation.to_a) }
        end
      rescue StandardError => er
        DabinFurniture.log("하부장 문 여닫기 준비 오류: #{er.class}: #{er.message}")
      end

      # 서랍 여닫기: 문 열기 버튼을 켠 채 서랍 앞판(또는 손잡이)을 누르면 레일을 따라 빠지고, 다시 누르면 들어간다
      module Slide
        def self.at(model, view, x, y)
          hit = model.raytest(view.pickray(x, y))
          return nil unless hit
          path = hit[1]
          i = path.index { |e| e.is_a?(Sketchup::Group) && e.get_attribute(DICT, 'sl') }
          return [path[i - 1], path[i]] if i && i.positive?
          path.each_cons(2) do |g, part|
            next unless g.respond_to?(:entities) && part.respond_to?(:name)
            fr = g.entities.grep(Sketchup::Group).find do |d|
              sv = d.get_attribute(DICT, 'sl')
              sv && (part.name.to_s.start_with?("#{d.name} ") || sv.to_s.include?(part.name.to_s.to_json))
            end
            return [g, fr] if fr
          end
          nil
        end

        def self.toggle(model, g, front)
          return if @anim
          sl = JSON.parse(front.get_attribute(DICT, 'sl').to_s)
          from = front.get_attribute(DICT, 'open').to_f
          to = from > 1.0 ? 0.0 : sl['d'].to_f
          pre = "#{front.name} "
          also = sl['m'].is_a?(Array) ? sl['m'] : []
          items = ([front] + g.entities.select { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && e != front && (e.name.to_s.start_with?(pre) || also.include?(e.name.to_s)) }).map do |e|
            [e, e.transformation, e.get_attribute(DICT, 'slh').to_i == 1 ? 0.5 : 1.0]
          end
          # 장 묶음 안에 들어가 있는(편집 중인) 동안에는 자리가 모델 전체 기준이다 → 장의 자리를 곱해 준다
          base = model.active_path && model.active_path.last == g ? model.edit_transform : Geom::Transformation.new
          inv = base.inverse
          pose = lambda { |t0, s| base * Geom::Transformation.translation(Geom::Vector3d.new(0, -s * MM, 0)) * inv * t0 }   # 장의 앞쪽 = -y
          model.start_operation('서랍 여닫기', true)
          t0 = Time.now.to_f; dur = 0.5
          @anim = UI.start_timer(0.02, true) do
            begin
              u = [(Time.now.to_f - t0) / dur, 1.0].min
              e = u * u * (3.0 - 2.0 * u)
              items.each { |it, tr, k| raise '서랍이 없어졌습니다' unless it.valid?; it.move!(pose.call(tr, (to - from) * e * k)) }
              g.definition.invalidate_bounds if g.valid? && g.respond_to?(:definition)
              model.active_view.invalidate
              if u >= 1.0
                UI.stop_timer(@anim); @anim = nil
                items.each { |it, tr, k| it.move!(tr); it.transformation = pose.call(tr, (to - from) * k) }   # 마지막 자리를 되돌리기 한 번에 남게 적는다
                front.set_attribute(DICT, 'open', to)
                g.definition.invalidate_bounds if g.respond_to?(:definition)
                model.commit_operation
                Sketchup.status_text = to > 1.0 ? '서랍을 열었습니다. 같은 서랍을 한 번 더 누르면 닫힙니다.' : '서랍을 닫았습니다.'
              end
            rescue StandardError => er
              UI.stop_timer(@anim) if @anim
              @anim = nil
              model.abort_operation
              DabinFurniture.log("서랍 여닫기 오류: #{er.class}: #{er.message}")
            end
          end
        rescue StandardError => er
          DabinFurniture.log("서랍 여닫기 오류: #{er.class}: #{er.message}")
        end
      end

      # skip = 코너를 찾을 때 빼고 볼 묶음(고치는 중인 옛 하부장 등) · spread = 코너에서 만난 옆 장도 맞춰 다시 만들지
      # 꼭지 · ㄷ자 손잡이 (상부장과 같은 모형): 문은 열리는 쪽 위 모서리에, 서랍 · 망장 앞판은 위쪽 가운데에 가로로 단다
      def self.handles(model, g, parts, kind0, dd, czh = '', hinges = nil)
        ub = defined?(DabinFurniture::Upper::Build) ? DabinFurniture::Upper::Build : nil
        return unless ub && ub.respond_to?(:handle_def)
        hds = {}
        doors = parts.select { |q| q[1] == :door }
        xmin = doors.map { |q| q[2] }.min; xmax = doors.map { |q| q[3] }.max
        doors.each do |q|
          name = q[0].to_s
          w = q[3] - q[2]; hg = q[7] - q[6]
          next if w < 110.0 || hg < 60.0 || name.include?('밥솥 레일')      # 밥솥 레일 앞 마감판에는 손잡이를 달지 않는다
          rear = (q[4] + q[5]) / 2.0 < dd / 2.0            # 거실 쪽(뒤)을 보는 문: 겉면이 뒤쪽
          kind = rear && !czh.to_s.empty? ? czh.to_s : kind0          # 거실 쪽 코너장은 손잡이를 따로 고를 수 있다
          next unless %w[knob pull].include?(kind)
          hd = hds.key?(kind) ? hds[kind] : (hds[kind] = ub.handle_def(model, kind))
          next unless hd
          hin = kind == 'pull' ? 88.0 : 40.0
          x = (q[2] + q[3]) / 2.0
          if (m = name.match(/\A(.*) 문 (\d+)\z/)) && w >= 2 * hin + 20.0
            sib = doors.select { |d| d[0].to_s.start_with?("#{m[1]} 문 ") }.sort_by { |d| d[2] }
            n = sib.size
            # 두 짝이면 서로 만나는 가운데 쪽에 (문 번호가 아니라 실제로 놓인 자리로 정한다 — 거실 쪽 코너장은 문 순서가 뒤집혀 있다). 한 짝이면 오른쪽에 — 다만 장의 오른쪽 끝(벽 · 코너 · EP 옆)에서 끝나는 한 짝 문은 반대로 왼쪽에 단다 (끝 쪽이 경첩)
            right = n == 1 ? !(q[3] >= xmax - 1.0 && q[2] > xmin + 1.0) : (sib.index { |d| d.equal?(q) } || 0).even?
            hq = (hinges || []).find { |h| h[:door].to_s == name }      # 경첩이 달린 문은 경첩 반대쪽에 손잡이를 단다
            right = hq[:x] < (q[2] + q[3]) / 2.0 if hq
            x = right ? q[3] - hin : q[2] + hin
          end
          z = hg < 110.0 ? (q[6] + q[7]) / 2.0 : q[7] - 45.0
          t = Geom::Transformation.new(Geom::Point3d.new(x * MM, -(rear ? q[4] : q[5]) * MM, z * MM))
          t *= Geom::Transformation.rotation(ORIGIN, Z_AXIS, Math::PI) unless rear      # 모형의 +y(문 앞) → 장의 앞쪽
          t *= Geom::Transformation.rotation(ORIGIN, Y_AXIS, Math::PI / 2.0) if kind == 'pull'      # ㄷ자 손잡이는 가로로
          inst = g.entities.add_instance(hd, t)
          inst.name = "#{name} 손잡이"
        end
      rescue StandardError => er
        DabinFurniture.log("하부장 손잡이 달기 오류: #{er.class}: #{er.message}")
      end

      # 빗각도어: 앞을 보는 문 · 서랍의 윗날을 안쪽으로 45도 깎는다 (윗면의 뒤쪽 꼭짓점을 문 두께만큼 내린다)
      def self.bevel(g, parts, dd)
        parts.each do |q|
          next unless q[1] == :door && (q[4] + q[5]) / 2.0 >= dd / 2.0 && q[7] - q[6] > 60.0
          next if q[0].to_s.include?('밥솥 레일')         # 밥솥 칸(레일 선반 앞판)은 손잡이를 바꿔도 네모 그대로 — 그 아래 서랍은 고른 손잡이대로
          pg = g.entities.grep(Sketchup::Group).find { |x| x.name == q[0] }
          next unless pg
          land = 3.0                                    # 윗날 끝은 칼날처럼 뾰족하지 않게 3 을 평평하게 남긴다 (그 뒤부터 45도)
          drop = q[5] - q[4] - land
          pg.entities.add_line(Geom::Point3d.new(q[2] * MM, -(q[5] - land) * MM, q[7] * MM), Geom::Point3d.new(q[3] * MM, -(q[5] - land) * MM, q[7] * MM))
          vs = pg.entities.grep(Sketchup::Edge).flat_map(&:vertices).uniq.select { |v| (v.position.z - q[7] * MM).abs < 0.001 && (v.position.y + q[4] * MM).abs < 0.001 }
          next if vs.empty?
          pg.entities.transform_by_vectors(vs, vs.map { Geom::Vector3d.new(0, 0, -drop * MM) })
        end
      rescue StandardError => er
        DabinFurniture.log("하부장 빗각도어 깎기 오류: #{er.class}: #{er.message}")
      end

      def self.build(model, plan, h, dd, o, skip = [], spread = true)
        cn = o[:isl] ? { l: nil, r: nil, nb: [], lg: [] } : Lower.sense(model, plan, h, dd, skip)      # 아일랜드는 혼자 서 있다 (코너를 찾지 않는다)
        o = o.merge(cl: cn[:l], cr: cn[:r])
        res = Lower.calc(o, plan[:w], h, dd)
        raise res[:error] if res[:error]
        g = model.active_entities.add_group
        res[:parts].each do |part|
          if part[1] == :top then top(g.entities, part, res[:holes], mat(model, :top), res[:tjoin], res[:tround], res[:tnotch])
          else DabinFurniture::Builder.box(g.entities, part, %i[door ep fill chan backp].include?(part[1]) ? nil : mat(model, part[1] == :wfall ? :top : part[1]))   # 겉면은 그룹 색을 따른다 (페인트통 한 번)
          end
        end
        handles(model, g, res[:parts], o[:handle].to_s, dd, o[:czh].to_s, res[:hinges]) if %w[knob pull].include?(o[:handle].to_s) || %w[knob pull].include?(o[:czh].to_s)
        bevel(g, res[:parts], dd) if o[:handle].to_s == 'bevel'
        # 경첩 (문을 눌러 여닫을 수 있게) · 서랍통과 언더레일 — 여기서 잘못되어도 하부장은 그대로 만들어진다
        begin
          ub = defined?(DabinFurniture::Upper::Build) ? DabinFurniture::Upper::Build : nil
          Hard.pushes(model, g, res[:pushes]) if res[:pushes] && !res[:pushes].empty?          # (경첩보다 먼저: 문에 붙는 캐치 판이 문과 함께 돌게)
          Hard.legs(model, g, res[:parts], o, dd - OVER - DT - BUMP)
          Hard.mangs(model, g, res[:mangs], dd - OVER) if res[:mangs] && !res[:mangs].empty?
          ub.hinges(model, g, res[:hinges]) if ub && ub.respond_to?(:hinges) && res[:hinges] && !res[:hinges].empty?
          Rail.drawers(model, g, res[:drawers], dd - OVER) if res[:drawers] && !res[:drawers].empty?
          (res[:slides] || []).each do |q|          # 이름이 다른 부재들이 함께 움직이는 것 (밥솥 레일 선반)
            fr = g.entities.grep(Sketchup::Group).find { |x| x.name == q[:front] }
            next unless fr
            ms = q[:mates].dup
            if q[:rail]                              # 선반 밑 언더레일 한 쌍 (움직이는 쪽은 선반과 함께)
              ms.concat(Rail.pair(model, g, q[:rail], dd - OVER))
            end
            fr.set_attribute(DICT, 'sl', { 'd' => q[:d].to_f, 'm' => ms }.to_json)
            fr.set_attribute(DICT, 'open', 0.0)
          end
          swings(g, res[:parts], dd)
        rescue StandardError => er
          DabinFurniture.log("하부장 경첩 · 레일 넣기 오류: #{er.class}: #{er.message} | #{(er.backtrace || []).first(3).join(' | ')}")
        end
        # 코너에서 한 면으로 만나는 판끼리(이 장의 백판 ↔ 옆 장의 코너 EP)는 이음선을 숨겨 한 장처럼 보이게 한다
        seam = lambda do |pg, axis, val|
          pg.entities.grep(Sketchup::Edge).each do |ed|
            a = ed.start.position; b = ed.end.position
            ed.hidden = true if ((axis == :x ? a.x : -a.y) - val * MM).abs < 0.002 && ((axis == :x ? b.x : -b.y) - val * MM).abs < 0.002
          end
        end
        res[:parts].each do |part|
          pg = g.entities.grep(Sketchup::Group).find { |q| q.name == part[0] }
          next unless pg
          if part[1] == :backp && part[4].abs < 0.01          # 맨 뒤 백판: 옆 장 끝에 맞닿는 쪽 끝
            seam.call(pg, :x, part[2]) if o[:cl] && o[:cl][:t] == :butt && o[:cl][:fl] && o[:cl][:x].to_f < 1.5
            seam.call(pg, :x, part[3]) if o[:cr] && o[:cr][:t] == :butt && o[:cr][:fl] && o[:cr][:x].to_f < 1.5
          elsif part[0].to_s.start_with?('코너 EP(')          # 코너 EP: 앞에 붙은 옆 장의 백판과 만나는 앞 끝
            c = part[0].include?('왼쪽') ? o[:cl] : o[:cr]
            seam.call(pg, :d, part[5]) if c && c[:t] == :blind && c[:fl]
          end
        end
        # 상판 바로 밑에 닿는 부재(옆판·보강목·목찬넬 등)의 윗선은 숨긴다 - 화면을 멀리 줄였을 때 얇은 상판 위로 속의 선이 비쳐 보이는 것을 막는다
        zlim = (h - o[:top_t] - 0.1) * MM
        g.entities.grep(Sketchup::Group).each do |pg|
          next if pg.name == '상판'
          pg.entities.grep(Sketchup::Edge).each { |ed| ed.hidden = true if ed.start.position.z >= zlim && ed.end.position.z >= zlim }
        end
        res[:dishes].each do |ds|          # 놓여 있던 식기세척기는 그대로 두고, 새로 넣기로 한 것만 넣는다
          defn = ::DabinAppliance::Dish::Build.definition(model, o[:dish][:fam])
          inst = g.entities.add_instance(defn, Geom::Transformation.translation(Geom::Vector3d.new(ds[:xc] * MM, -ds[:back] * MM, 0)))
          inst.set_attribute('DabinAppliance', 'item', 'dish')
        end
        sink(g.entities, model, res[:sink]) if res[:sink]
        faucet(g.entities, model, res[:sink], o[:top_t], o[:faucet]) if res[:sink] && o[:faucet]
        res[:cooks].each do |ck|
          begin
            cdef = ::DabinAppliance::Cook::Build.definition(model, o[:cook])
            ci = g.entities.add_instance(cdef, Geom::Transformation.translation(Geom::Vector3d.new(ck[:xc] * MM, -ck[:dcen] * MM, h * MM)))
            ci.set_attribute('DabinAppliance', 'item', 'cooktop')
          rescue StandardError => er
            DabinFurniture.log("인덕션 넣기 오류: #{er.class}: #{er.message}")
          end
        end
        tr = Geom::Transformation.axes(plan[:origin], plan[:right], plan[:out].reverse, Z_AXIS)
        g.material = mat(model, :door)
        g.transformation = DabinFurniture.et.inverse * tr
        # 로봇청소기: 스테이션과 로봇은 하부장 묶음 밖(모델 맨 위)에 따로 놓는다 - 클릭하면 돌아다니는 기능이 그대로 되게
        res[:robos].each { |rq| rq[:rear] ? robot(model, tr, rq[:xc], 22.0, o[:robo], true) : robot(model, tr, rq[:xc], res[:kd1] || 0.0, o[:robo]) }
        g.name = "#{o[:isl] ? '아일랜드' : '하부장'} #{plan[:w].round}×#{h.round}×#{dd.round} · #{res[:mods].map { |m| TYPES[m[:t]] || '마감판' }.join(' + ')}"
        g.set_attribute(DICT, 'kind', o[:isl] ? 'island' : 'lower')
        g.set_attribute(DICT, 'uid', "#{Time.now.to_f}-#{rand(1_000_000)}")      # 세트를 풀었다 쌀 때 같은 하부장을 다시 찾는 표
        # 나중에 이 하부장을 클릭해서 고칠 수 있게, 크기와 그때의 설정을 묶음에 적어 둔다
        g.set_attribute(DICT, 'dim', [plan[:w].to_f, h.to_f, dd.to_f])
        g.set_attribute(DICT, 'cfg', Lower.cfg_of(o).to_json)
        g.set_attribute(DICT, 'xa', (res[:span] || [0.0, plan[:w]])[0].to_f)       # 실제로 차지하는 범위 (옆 장이 코너를 찾을 때 쓴다)
        g.set_attribute(DICT, 'xb', (res[:span] || [0.0, plan[:w]])[1].to_f)
        g.set_attribute(DICT, 'csig', [cn[:l], cn[:r]].inspect)
        if spread
          bad = cn[:nb].select(&:valid?).map { |nb| rebuild(model, nb) }
          DabinFurniture.log("옆 하부장 다시 만들기 결과: #{bad.inspect}") unless bad.empty?
          @warn = bad.include?(:old) ? :old : (bad.include?(:error) ? :error : nil)
        end
        @last = g
        g.layer = model.layers[DabinFurniture::TAG] || model.layers.add(DabinFurniture::TAG)
        res
      end
    end

    # 바닥에 놓인 박스인가 (박스 밑 바로 아래 30mm 안에 바닥이 있거나, 밑이 높이 0)
    def self.floor_box?(model, box)
      pl = box[:plan]
      return false if box[:h] > 1100.0 || box[:h] < 500.0
      return true if pl[:origin].z.to_f.abs < 1.0 * MM
      c = pl[:origin].offset(pl[:right], pl[:w] * MM / 2.0).offset(pl[:out], box[:d] * MM / 2.0)
      o = c.offset(Z_AXIS, -1.0 * MM)
      4.times do
        r = model.raytest([o, Z_AXIS.reverse])
        return false unless r
        hit_self = (r[1] || []).any? { |e| box[:ents].include?(e) }
        return o.distance(r[0]).to_f / MM < 30.0 unless hit_self
        o = r[0].offset(Z_AXIS, -0.5 * MM)
      end
      false
    rescue StandardError
      false
    end

    # 박스를 고르기 전에 설정창만 보여 줄 때 쓰는 예시 (가로 2400 × 높이 870 × 깊이 600)
    class Ghost
      def initialize; @box = { h: 870.0, d: 600.0 }; end
      def ghost?; true; end
      # 예시 가로: 기본 2400. 넣어 둔 칸이 2400 에 다 안 들어가면, 다 들어가는 가로까지 예시를 넓혀서 보여 준다 ('칸이 다 안 들어갑니다'가 뜨지 않게)
      def gw
        o = Lower.opts
        (0..12).map { |i| 2400.0 + 450.0 * i }.find { |w| !Lower.calc(o, w, 870.0, 600.0)[:error] } || 2400.0
      rescue StandardError
        2400.0
      end

      def plan; { w: gw }; end
      def found; []; end
      def opts; Lower.opts; end
      def result; Lower.calc(opts, gw, 870.0, 600.0); end
      def changed; Panel.push(self); end
      def commit; DabinFurniture::Hub.again; end        # 박스를 아직 안 골랐으면 알림창 대신 박스 고르기로 바로 들어간다
      def cancel; Panel.close; end
      def closed; end
    end

    # 박스를 하부장으로 바꾸는 도구 (상부장 넣기 도구가 바닥 박스를 만나면 넘겨준다)
    class Tool
      def initialize(box)
        @box = box
      end

      def activate
        @view = Sketchup.active_model.active_view
        @found = Lower.find_dishes(Sketchup.active_model, plan, @box[:d])
        @rexp = Lower.isl? ? nil : Lower.sense_back(Sketchup.active_model, plan, @box[:h], @box[:d])      # 하부장: 뒤가 벽에 막히지 않은 범위 (뒤쪽 사용에 쓴다)
        # 새 박스: 끝이 벽에 닿지 않고 트여 있으면 그쪽 EP 를 알아서 켠다 (닿아 있으면 끈다). 설정창에서 다시 바꿀 수 있다. 코너 쪽은 EP 가 들어가지 않는다
        @ends = Lower.isl? ? nil : Lower.sense_ends(Sketchup.active_model, plan, @box[:h], @box[:d])
        if !Lower.isl? && !@box[:edit] && (en = @ends)
          Sketchup.write_default(DICT, 'lower_ep_l', en[0] ? 1 : 0)
          Sketchup.write_default(DICT, 'lower_ep_r', en[1] ? 1 : 0)
        end
        # 새 박스를 인식했는데 넣어 둔 칸이 하나도 없을 때만(초기화했거나 다 뺀 상태) 가로에 맞춰 문장으로 바로 펼쳐 보여 준다.
        # 넣어 둔 칸 구성이 있으면 그대로 쓴다 (전처럼)
        # 박스를 클릭하면 언제나 미리보기가 바로 떠야 한다: 넣어 둔 칸이 그 박스에 들어가면 그대로 쓰고,
        # 칸이 없거나(초기화) 그 가로에 다 안 들어가면 문장으로 자동으로 채운다 (ㄱ자·ㄷ자의 남은 다리도 마찬가지)
        need = !@box[:edit] && Lower.mods.empty?
        if !@box[:edit] && !need
          r0 = begin
            result
          rescue StandardError
            nil
          end
          need = true if r0 && r0[:error].to_s.include?('칸이')
        end
        if need
          one = begin                               # 칸이 실제로 들어가는 가로 (코너 · EP · 옆 마감을 뺀 곳)
            Lower.calc(opts.merge(mods: [{ t: 'door', w: 0.0, n: 3, dn: 0 }]), plan[:w], @box[:h], @box[:d])[:mods].map { |q| q[:x1] - q[:x0] }.first
          rescue StandardError
            nil
          end
          aw = one || plan[:w]
          Lower.save_mods(Lower.auto_mods(aw))
        end
        DabinFurniture::Hub.enter(self)
        DabinFurniture::Hub.box = @box
        Panel.show(self)
        help
        @view.invalidate
        DabinFurniture.log("#{Lower.label}: 박스 #{plan[:w].round}×#{@box[:h].round}×#{@box[:d].round} 설정창 띄움 (#{DabinFurniture::Hub.owner})")
      rescue StandardError => e
        DabinFurniture.log("#{Lower.label} 도구 켜기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
      end

      def deactivate(view)
        @done = true
        Panel.drop(self)
        if %w[lower island].include?(DabinFurniture::Hub.mode)   # 창은 그대로 두고 예시 상태로만 돌린다 (닫았다 다시 띄우면 깜빡인다)
          DabinFurniture::Hub.idle_page              # 예시 화면 대신 기다리는 화면 (창은 그대로 두고 내용만 바꾼다)
        else
          Panel.close
        end
        DabinFurniture::Hub.leave(self)        # 선택 도구 등으로 나간 것이면 설정창을 다시 띄워 둔다
        view.invalidate
      end

      def resume(view)
        help
        view.invalidate
      end

      def help
        n = (@found || []).size
        Sketchup.status_text = "하부장: #{n > 0 ? "박스 안의 식기세척기 #{n}대를 알아봤습니다. 그 자리에 맞춰 만듭니다. | " : ''}설정창에서 칸을 고르면 박스에 미리보기가 바뀝니다. | Enter = 만들기 | Esc = 취소"
      end

      def found
        @found || []
      end

      # 지금 설정 + 놓여 있는 식기세척기 (칸 목록의 식기세척기 표시 수를 거기에 맞춘다)
      def corners
        return { l: nil, r: nil, nb: [] } if Lower.isl?
        return { l: @box[:pre][:l], r: @box[:pre][:r], nb: [] } if @box[:split] && @box[:pre]      # ㄱ자 덩어리(아직 안 나눔): 모양에서 읽은 코너로 미리 보여 준다
        @cn ||= Lower.sense(Sketchup.active_model, plan, @box[:h], @box[:d], @box[:uid] ? [@box[:uid]] : @box[:ents].grep(Sketchup::Group))   # 세트 안의 다리를 고칠 때는 그 다리만 빼고 본다
      end

      def opts
        o = Lower.opts
        o[:cl] = corners[:l]; o[:cr] = corners[:r]
        o[:found] = found
        o[:rexp] = @rexp if o[:rear] && @rexp
        o[:eopen] = @ends if o[:rear] && @ends
        x0 = o[:ep_l] ? ET : 0.0; x1 = plan[:w] - (o[:ep_r] ? ET : 0.0)
        if o[:isl] && (sq = step_now)
          o[:isl] = o[:isl].merge(step: sq)       # 단이 진 박스: 모양은 박스(고칠 때는 만들 때 적어 둔 것)에서 온다
        end
        if o[:isl]                               # 아일랜드: 통이 들어가는 범위 (옆 마감 · 끝 자리를 뺀 곳)
          st = o[:isl][:side] == 'wf' ? o[:top_t] : (o[:isl][:side] == 'ep' ? ET : 0.0)
          x0 = st + (o[:isl][:seat] == 'l' ? o[:isl][:sw] + ET : 0.0); x1 = plan[:w] - st - (o[:isl][:seat] == 'r' ? o[:isl][:sw] + ET : 0.0)
          if (sq = o[:isl][:step]) && sq[:front]         # 앞이 나온 쪽인 단 박스: 앞 장은 그 폭 안에만
            x0 += sq[:x0].to_f; x1 -= plan[:w] - sq[:x1].to_f
          end
        end
        fit = Lower.fit(o[:mods], found, x0, x1)
        if fit != o[:mods]
          o[:mods] = fit
          Lower.save_mods(fit)
        end
        o
      end

      def plan
        @box[:plan]
      end

      # 지금 박스의 단 모양 (새 박스 = 읽은 것 · 고칠 때 = 만들 때 적어 둔 것)
      def step_now
        @box[:step] || (@box[:cfg].is_a?(Hash) ? Lower.step_of(@box[:cfg]['isl']) : nil)
      end

      # 앞뒤 바꾸기 (아일랜드): 반대쪽 면을 앞(주방 쪽 · 문)으로 본다. 단이 진 박스도 된다 (곧은 쪽 ↔ 나온 쪽)
      def flip
        return UI.beep unless Lower.isl?
        pl = @box[:plan]
        sq = step_now
        @box[:step] = { x0: pl[:w] - sq[:x1].to_f, x1: pl[:w] - sq[:x0].to_f, d1: sq[:d1].to_f, front: !sq[:front] } if sq
        @box[:plan] = pl.merge(origin: pl[:origin].offset(pl[:right], pl[:w] * MM).offset(pl[:out], @box[:d] * MM), right: pl[:right].reverse, out: pl[:out].reverse)
        @found = Lower.find_dishes(Sketchup.active_model, plan, @box[:d])
        changed
      end

      def result
        Lower.calc(opts, plan[:w], @box[:h], @box[:d])
      end

      def changed
        Panel.push(self)
        (@view || Sketchup.active_model.active_view).invalidate
      end

      def onReturn(_view)
        commit
      end

      def onCancel(_reason, _view)
        cancel
      end

      def closed
        cancel unless @done
      end

      def back_to_picker
        @done = true
        DabinFurniture::Hub.box = nil
        Sketchup.active_model.select_tool(DabinFurniture::BoxTool.new)
      end

      def cancel
        back_to_picker
      end

      def commit
        return if @done                            # 이미 끝난 도구(만들기를 두 번 눌렀을 때 등)는 다시 만들지 않는다
        model = Sketchup.active_model
        res = result
        if res[:error]
          UI.messagebox("만들 수 없습니다.\n#{res[:error]}")
          return
        end
        isl = Lower.isl?
        model.start_operation(isl ? (@box[:edit] ? '아일랜드 고치기' : '박스를 아일랜드로') : (@box[:edit] ? '하부장 고치기' : '박스를 하부장으로'), true)
        begin
          if @box[:split] && !isl                         # ㄱ자·ㄷ자 덩어리: 만들 때 비로소 다리별로 나눈다 (같은 작업 안 - 되돌리기 한 번에 덩어리로 돌아간다)
            nbx = DabinFurniture::BoxTool.new.split_box(model, @box, false)
            raise 'ㄱ자 박스를 다리별로 나누지 못했습니다.' unless nbx
            @box = nbx
            @cn = nil
            (@box[:rest] || []).each do |rq|       # 남은 다리: 박스로 두되 자리·크기를 적어 둔다 (같은 덩어리에 들어가고, 나중에 클릭해서 만든다)
              ap = Lower.auto_plan(@box[:rect], rq[:pts])
              Lower.leg_box(model, ap[0], @box[:h], ap[1], nil, rq[:g]) if ap && rq[:g] && rq[:g].valid?
            end
          end
          old = @box[:edit] ? @box[:ents].first : nil
          keep = old && old.valid? ? [old.material, old.layer] : nil
          Lower.unwrap_sets(model, plan, @box[:h], @box[:d]) unless isl     # 근처의 세트를 다리별 하부장으로 잠깐 풀어 놓고 만든다 (끝에 다시 합친다)
          if @box[:pendleg] && !isl                        # 세트 안의 아직 안 만든 다리: 풀려서 되살아난 그 박스를 가구로 바꾼다
            pg = model.active_entities.grep(Sketchup::Group).find { |q| q.get_attribute(DICT, 'leg') && q.get_attribute(DICT, 'uid') == @box[:uid] }
            raise '만들 다리 박스를 찾지 못했습니다.' unless pg
            @box[:ents] = [pg]
          end
          if old && !old.valid?                    # 세트 안에 있던 하부장: 풀린 것 가운데 같은 표를 가진 것을 찾는다
            old = @box[:uid] ? model.active_entities.grep(Sketchup::Group).find { |q| q.get_attribute(DICT, 'uid') == @box[:uid] } : nil
            raise '고칠 하부장을 찾지 못했습니다.' unless old
            @box[:ents] = [old]
          end
          if old                                   # 고치기: 딸린 로봇청소기는 새로 놓이므로 먼저 지운다
            rb = Lower.own_robots(model, plan, @box[:d])
            model.entities.erase_entities(rb) unless rb.empty?
          end
          Build.build(model, plan, @box[:h], @box[:d], opts, @box[:ents].grep(Sketchup::Group))
          if keep && (ng = Build.last) && ng.valid?   # 입혀 둔 색과 태그는 그대로
            ng.material = keep[0] if keep[0] && keep[0].valid?
            ng.layer = keep[1] if keep[1] && keep[1].valid?
          end
          gone = @box[:ents].select(&:valid?)
          model.active_entities.erase_entities(gone) unless gone.empty?
          DabinFurniture::Plan.retop(model) if defined?(DabinFurniture::Plan) && DabinFurniture::Plan.respond_to?(:retop)      # 도안으로 만든 장을 고쳤으면 한 장짜리 상판에 다시 합친다
          Lower.wrap_sets(model) unless isl                   # 코너로 이어진 하부장들은 한 묶음으로
          model.commit_operation
          wn = Build.warn
        rescue StandardError => e
          model.abort_operation
          DabinFurniture.log("박스→하부장 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
          UI.messagebox("하부장으로 바꾸지 못했습니다.\n#{e.message}")
          return
        end
        back_to_picker
        Sketchup.status_text = '코너에서 만난 옆 하부장은 설정이 저장되기 전에 만든 것이라 자동으로 맞추지 못했습니다. 그 하부장을 클릭해서 다시 만들면 맞춰집니다.' if wn == :old
      end

      def world(x, d, z)
        pl = plan
        pl[:origin].offset(pl[:right], x * MM).offset(pl[:out], d * MM).offset(Z_AXIS, z * MM)
      end

      def getExtents
        bb = Geom::BoundingBox.new
        [[0, 0, 0], [plan[:w], @box[:d] + 700, @box[:h]]].each { |q| bb.add(world(*q)) }
        bb
      end

      def text(view, pt, str, col, dx = -20)
        sc = view.screen_coords(pt)
        begin
          view.draw_text(Geom::Point3d.new(sc.x + dx, sc.y - 8, 0), str, color: col, size: 12, bold: true)
        rescue StandardError
          view.draw_text(Geom::Point3d.new(sc.x + dx, sc.y - 8, 0), str)
        end
      end

      # 미리보기: 문·서랍(파랑) · 마감판·EP(보라) · 걸레받이(주황) · 상판(회색) · 식기세척기 자리(초록)
      def draw(view)
        res = result
        if res[:error]
          text(view, world(plan[:w] / 2.0, @box[:d], @box[:h] / 2.0), res[:error], Sketchup::Color.new(215, 50, 40), -120)
          return
        end
        styles = { door: [[40, 110, 230, 80], [30, 90, 200]], fill: [[120, 90, 200, 90], [100, 70, 180]], ep: [[120, 90, 200, 90], [100, 70, 180]],
                   kick: [[240, 120, 20, 100], [220, 100, 10]], wfall: [[120, 124, 130, 120], [70, 74, 80]], chan: [[40, 44, 50, 150], [30, 34, 40]], apron: [[120, 124, 130, 120], [70, 74, 80]], top: [[120, 124, 130, 120], [70, 74, 80]] }
        view.line_stipple = ''
        res[:parts].each do |_n, kind, x0, x1, d0, d1, z0, z1, rear|
          st = styles[kind]
          next unless st
          d1 = d0 if rear                              # 뒤 장의 문은 뒤쪽 면에 그린다
          next if kind == :wfall
          d1 = rear ? -2.0 : @box[:d] + 2.0             # 박스 면 뒤에 숨어 흐리게 보이지 않게, 언제나 박스 앞·뒤 면보다 살짝 밖에 그린다
          front = [[x0, z0], [x1, z0], [x1, z1], [x0, z1]].map { |x, z| world(x, d1, z) }
          view.drawing_color = Sketchup::Color.new(*st[0])
          view.draw(GL_POLYGON, front)
          view.line_width = 2
          view.drawing_color = Sketchup::Color.new(*st[1])
          view.draw(GL_LINE_LOOP, front)
        end
        green = Sketchup::Color.new(20, 140, 70)
        df = @box[:d] - OVER
        res[:mods].each do |m|
          text(view, world((m[:x0] + m[:x1]) / 2.0, df, @box[:h] + 40.0), "#{TYPES[m[:t]] || '마감판'} #{(m[:x1] - m[:x0]).round}", m[:t] == 'dish' ? green : Sketchup::Color.new(20, 60, 150), -30)
        end
        if Lower.isl?          # 아일랜드: 어느 쪽이 앞(주방 · 문)이고 어느 쪽이 뒤(거실)인지 그 면에 적어 둔다
          ly = res[:isl] || {}
          fx = ly[:xa] && ly[:xb] ? (ly[:xa] + ly[:xb]) / 2.0 : plan[:w] / 2.0
          rx = ly[:ra] && ly[:rb] && ly[:sdp].to_f > 1.0 ? (ly[:ra] + ly[:rb]) / 2.0 : plan[:w] / 2.0
          [[world(fx, @box[:d] + 2.0, @box[:h] * 0.45), '앞 (주방 쪽 · 문)', -50], [world(rx, -2.0, @box[:h] * 0.45), '뒤 (거실 쪽)', -36]].each do |pt3, str, dx|
            sc = view.screen_coords(pt3)
            begin
              view.draw_text(Geom::Point3d.new(sc.x + dx, sc.y - 9, 0), str, color: Sketchup::Color.new(10, 40, 120), size: 14, bold: true)
            rescue StandardError
              view.draw_text(Geom::Point3d.new(sc.x + dx, sc.y - 9, 0), str)
            end
          end
        end
        res[:shown].each do |ds|
          fr = [[ds[:x0] + 1.0, 0.0], [ds[:x1] - 1.0, 0.0], [ds[:x1] - 1.0, ds[:h]], [ds[:x0] + 1.0, ds[:h]]].map { |x, z| world(x, ds[:back] + ds[:d], z) }
          view.drawing_color = Sketchup::Color.new(20, 140, 70, 60)
          view.draw(GL_POLYGON, fr)
          view.line_width = 2
          view.drawing_color = green
          view.draw(GL_LINE_LOOP, fr)
          text(view, world(ds[:xc], ds[:back] + ds[:d], ds[:h] / 2.0), ds[:found] ? '놓여 있는 식기세척기' : '식기세척기 (새로 넣음)', green, -50)
        end
      rescue StandardError => e
        DabinFurniture.log("하부장 미리보기 오류: #{e.class}: #{e.message}")
      end
    end

    module Panel
      def self.close
        DabinFurniture::Hub.keep(@dlg) if defined?(DabinFurniture::Hub)
        DabinFurniture::Hub.shut(@dlg)
      rescue StandardError
        nil
      end

      def self.drop(tool); @tool = nil if @tool.equal?(tool); end      # 끝난 도구는 설정창 버튼에서 떼어 낸다

      def self.key; Lower.isl? ? 'DabinFurnitureIsland' : 'DabinFurnitureLower2'; end

      def self.state(tool)
        o = tool.opts
        res = tool.result
        dishes = defined?(::DabinAppliance::Dish) ? ::DabinAppliance::Dish::LIST.map { |f| { id: f[:id], name: "#{f[:brand]} #{f[:code]}#{f[:look] == 'ss_ao' ? ' 오토오픈' : ''}#{f[:kind] == 'fs' ? ' 프리스탠딩' : ' 빌트인'}" } } : []
        { w: tool.plan[:w].round(1), h: tool.instance_variable_get(:@box)[:h].round(1), d: tool.instance_variable_get(:@box)[:d].round(1),
          top_t: o[:top_t], kick_h: o[:kick_h], ep_l: o[:ep_l], ep_r: o[:ep_r], back: o[:back], cblind: [o[:cl], o[:cr]].any? { |c| c && c[:t] == :blind }, cbutt: [o[:cl], o[:cr]].any? { |c| c && c[:t] == :butt }, nk: o[:nk] ? true : false, nc: o[:nc] ? true : false, isl: (o[:isl] ? o[:isl].reject { |k, _| k == :rmods } : (o[:rear] ? o[:rear].reject { |k, _| k == :rmods }.merge(low: true) : nil)), lay: res[:isl], rmods: (res[:rear] ? res[:rear][:mods] : []), rparts: (res[:rview] || []), rcells: (res[:rear] ? res[:rear][:cells] : []), mods: o[:mods], dish: o[:dish] ? o[:dish][:id] : '', dishes: dishes,
          parts: res[:parts].map { |q| [(q[8] == :rear ? 'r_' : '') + q[1].to_s] + q[2, 6].map { |n| n.round(1) } }, cells: res[:mods], ds: res[:shown], found: tool.found.size, ghost: tool.respond_to?(:ghost?) && tool.ghost?, notes: DabinFurniture::Hub.door_notes(res[:parts]) + res[:notes], error: res[:error],
          faucet: o[:faucet] || 'none', faucets: Lower.faucets,
          sink: o[:sink] ? o[:sink][:id] : 'none', sinks: Lower.sink_list, bowl: res[:sink] ? { x0: res[:sink][:cx] - res[:sink][:fam][:iw] / 2.0, x1: res[:sink][:cx] + res[:sink][:fam][:iw] / 2.0 } : nil, cooks: res[:cooks], robo: !o[:robo_put] ? 'none' : (o[:robo] ? o[:robo][:id] : 'none'), robos: (defined?(::DabinAppliance::Robo) ? ::DabinAppliance::Robo::LIST.map { |f| { id: f[:id], name: "#{f[:brand]} #{f[:name]}" } } : []), cookname: o[:cook] ? ::DabinAppliance::Cook.label(o[:cook]) : '' }
      end

      def self.push(tool)
        return unless @dlg && @dlg.visible? && DabinFurniture::Hub.owner == key
        @dlg.execute_script("setState(#{state(tool).to_json})")
      rescue StandardError => e
        DabinFurniture.log("하부장 설정창 그림 오류: #{e.class}: #{e.message}")
      end

      def self.html(tool)
        types = TYPES.to_json
        <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;font-size:13px}
.head{padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.head span{font-size:12px;font-weight:normal;color:#7a8494;margin-left:8px}
.box{background:#fff;border:1px solid #dde2ea;border-radius:10px;margin:10px 12px;padding:10px 12px}
.chips{display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.chips b{font-size:12px;color:#5d6877;margin-right:2px}
.chips button{border:1px solid #cfd6e0;background:#fff;border-radius:16px;padding:6px 12px;font-family:inherit;font-size:13px;cursor:pointer}
.chips button:hover{background:#eef4ff;border-color:#1f64d6}
.chips button.on{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.chips button.del{border-color:#e0b4b0;color:#c0392b}
.chips input[type=number]{width:70px;padding:6px 6px;border:1px solid #cfd6e0;border-radius:8px;font-family:inherit;font-size:13px}
#selbar{min-height:36px;margin-top:8px;padding-top:8px;border-top:1px dashed #dde2ea}
#selbar .nm{font-size:14px;font-weight:bold;color:#1f64d6;margin-right:6px}
#selbar .tip{color:#8a93a1}
.sep{width:1px;height:22px;background:#dde2ea;margin:0 4px}
.opt{display:flex;gap:14px;align-items:center;flex-wrap:wrap}
.opt label{display:flex;align-items:center;gap:5px}
.opt input[type=number]{width:60px;padding:5px 6px;border:1px solid #cfd6e0;border-radius:6px;font-family:inherit}
.opt select{padding:5px 6px;border:1px solid #cfd6e0;border-radius:6px;font-family:inherit;max-width:230px}
#notes{font-size:12.5px;line-height:1.6;color:#b5531a;margin:0 14px}
#notes .err{color:#d03a2e;font-weight:bold}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:8px 12px 12px;position:sticky;bottom:0;background:#eef1f5;border-top:1px solid #dde2ea}
.stp{display:flex;align-items:center;gap:8px;font-size:14px;font-weight:bold;margin-bottom:9px}
.stp i{font-style:normal;width:22px;height:22px;border-radius:50%;background:#1f64d6;color:#fff;display:inline-flex;align-items:center;justify-content:center;font-size:12px}
.stp small{font-weight:normal;font-size:12px;color:#8a93a1}
.cards{display:flex;gap:6px}
.cards button{flex:1;min-width:0;border:1.5px solid #d3d9e2;border-radius:9px;background:#fafbfc;padding:5px 2px 6px;font-family:inherit;font-size:12px;cursor:pointer;text-align:center}
.cards button:hover{border-color:#1f64d6;background:#f3f7ff}
.cards button.on{border-color:#1f64d6;background:#eaf2ff;color:#1857c2;font-weight:bold;box-shadow:0 0 0 2px #cfe0ff}
.cards svg{display:block;margin:0 auto 3px;pointer-events:none}
.lab{font-size:11.5px;color:#8a93a1;margin:8px 0 3px}.lab b{color:#1857c2}
#oth{cursor:pointer}#oth:hover svg{outline:2px solid #9dbcf5;outline-offset:-2px;border-radius:8px}
.row3{margin-bottom:8px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
</style></head><body>
#{DabinFurniture::Hub.tabs_html(Lower.scope)}
<div class="head">#{Lower.label}<span id="size"></span><span id="fnd" style="color:#17844f;font-weight:bold"></span></div>
<div class="box" id="islbox">
  <div class="stp"><i>1</i>모양 <small>뒤쪽(거실 쪽)을 어떻게 쓸지 그림에서 고르세요</small></div>
  <div class="cards" id="shape"></div>
  <div style="display:flex;gap:12px;align-items:center;margin-top:9px">
    <div class="chips" id="seatbar" style="flex:1;min-width:0;align-content:center"></div>
    <div style="flex:none;text-align:center">
      <svg id="plan" width="290" height="130" viewBox="0 0 290 130" style="display:block"></svg>
      <div class="chips" id="flipbar" style="justify-content:center;margin-top:5px"><button onclick="sketchup.flip()" title="찍은 면을 주방 쪽(문)으로 볼지 거실 쪽으로 볼지 바꿉니다">앞뒤 바꾸기 (주방 ↔ 거실)</button></div>
    </div>
  </div>
</div>
<div class="box">
  <div class="stp"><i id="n2">2</i>칸 <small>칸을 넣고, 그림에서 칸을 누르면 그 칸의 폭 · 문짝 · 서랍 단수를 바꿉니다</small></div>
  <div class="chips" id="viewbar" style="display:none"></div>
  <div class="chips" id="add"></div>
  <div class="lab" id="picl" style="display:none"></div>
  <svg id="pic" width="672" height="290" viewBox="0 0 672 290" style="margin-top:8px;display:block"></svg>
  <div class="chips" id="selbar"></div>
  <div id="oth" style="display:none"><div class="lab" id="othl"></div><svg id="pic2" width="672" height="104" viewBox="0 0 672 104" style="display:block"></svg></div>
</div>
<div id="notes"></div>
<div class="box">
  <div class="stp"><i id="n3">3</i>기기 · 마감 <small>안 쓰는 것은 "없음" 그대로 두면 됩니다</small></div>
  <div class="chips row3" id="sidebar"></div>
  <div class="chips row3" id="kcbar"></div>
  <div class="opt">
  <span class="chips" id="lkc" style="display:#{Lower.isl? ? 'none' : 'inline-flex'}"></span>
  <label#{Lower.isl? ? ' style="display:none"' : ''}>걸레받이 높이 <input type="number" id="kick_h" step="10"></label>
  <label>상판 두께 <input type="number" id="top_t" step="1"></label>
  <label#{Lower.isl? ? ' style="display:none"' : ''}><input type="checkbox" id="ep_l"> 왼쪽 EP</label>
  <label#{Lower.isl? ? ' style="display:none"' : ''}><input type="checkbox" id="ep_r"> 오른쪽 EP</label>
  <label#{Lower.isl? ? ' style="display:none"' : ''}><input type="checkbox" id="back"> 백판 (아일랜드 뒤 마감)</label>
  <label>싱크볼 <select id="sink"></select></label>
  <label>수전 <select id="faucet" style="max-width:170px"></select></label>
  <label id="dishwrap">식기세척기 <select id="dish"></select></label>
  <label id="robowrap">로봇청소기 <select id="robo"></select></label>
</div></div>
<div class="foot"><button onclick="resetCells()" style="margin-right:auto" title="넣어 둔 칸을 전부 뺍니다 (걸레받이·상판·EP·싱크볼 같은 설정은 그대로)">초기화</button><button onclick="sketchup.cancel()">취소</button><button class="ok" onclick="mk()">만들기</button></div>
<script>
var VIEW='f',TYPES=#{types},S=null,sel=-1,G={k:1,x0:0},drag=null,FOUND=#{tool.found.size};
var PRE={door:[0,400,450,500,600,800],drawer:[0,600,800,900],cook:[0,600,800,900],mang:[150,200,300],sink:[0,900,1000],robo:[600,0],rice:[0,500,600]};
// 미리보기에서 칸을 고른 뒤 Delete 키를 누르면 그 칸을 뺀다 ('빼기' 버튼과 같다). 숫자 칸에 글자를 치는 중에는 그대로 둔다
// 칸을 고른 뒤 방향키 ← → 를 누르면 그 칸이 한 칸씩 옆으로 옮겨진다 (숫자 칸에 글자를 치는 중에는 그대로 둔다)
document.addEventListener('keydown',function(e){if(e.key!='ArrowLeft'&&e.key!='ArrowRight')return;if(/^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName))return;
  if(typeof sel!='number'||sel<0||!S||!S.mods||!S.mods[sel]||fixed(sel))return;e.preventDefault();
  var to=sel+(e.key=='ArrowLeft'?-1:1);if(to<0||to>=S.mods.length)return;var m=S.mods.splice(sel,1)[0];S.mods.splice(to,0,m);sel=to;send();});
document.addEventListener('keydown',function(e){if(e.key!='Delete')return;if(/^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName))return;if(typeof sel=='number'&&sel>=0&&S&&S.mods&&S.mods[sel]&&!fixed(sel)){e.preventDefault();S.mods.splice(sel,1);sel=-1;send();}});
var NEW={drawer:600,mang:200,robo:600,rice:600};
// 1 모양 그림 (위에서 본 모습: 회색 = 앞 장, 파랑 = 뒤쪽 수납, 점선 + 동그라미 = 의자 자리)
function shp(body){return '<svg width="92" height="40" viewBox="0 0 92 40">'+body+'</svg>';}
var ST='<circle r="4.5" fill="#e0a13a" cy="8" cx="',FR='<rect x="6" y="18" width="80" height="18" fill="#c9d2de"/>';
var SHAPE={none:['뒤 막음',shp(FR+'<rect x="6" y="13" width="80" height="5" fill="#8a93a1"/>')],
  seat:['의자 자리',shp(FR+'<rect x="6" y="5" width="80" height="13" fill="#fff" stroke="#8a93a1" stroke-dasharray="3 2"/>'+ST+'26"/>'+ST+'46"/>'+ST+'66"/>')],
  store:['수납장',shp(FR+'<rect x="6" y="7" width="80" height="11" fill="#9db7e6"/><line x1="33" y1="7" x2="33" y2="18" stroke="#fff"/><line x1="60" y1="7" x2="60" y2="18" stroke="#fff"/>')],
  mix:['의자 + 수납',shp(FR+'<rect x="6" y="5" width="40" height="13" fill="#fff" stroke="#8a93a1" stroke-dasharray="3 2"/>'+ST+'18"/>'+ST+'34"/><rect x="46" y="7" width="40" height="11" fill="#9db7e6"/><line x1="66" y1="7" x2="66" y2="18" stroke="#fff"/>')],
  l:['왼쪽 끝 자리',shp('<rect x="26" y="18" width="60" height="18" fill="#c9d2de"/><rect x="6" y="18" width="20" height="18" fill="#fff" stroke="#8a93a1" stroke-dasharray="3 2"/><circle r="4.5" fill="#e0a13a" cx="16" cy="10"/>')],
  r:['오른쪽 끝 자리',shp('<rect x="6" y="18" width="60" height="18" fill="#c9d2de"/><rect x="66" y="18" width="20" height="18" fill="#fff" stroke="#8a93a1" stroke-dasharray="3 2"/><circle r="4.5" fill="#e0a13a" cx="76" cy="10"/>')]};
// 지금 고치지 않는 쪽(앞 ↔ 뒤)도 밑에 작게 같이 보여 준다. 그 그림을 누르면 그쪽 칸을 고치게 된다 (보는 쪽 버튼 대신)
function other(){var on=!!(S.isl&&(!S.isl.low||S.isl.seat=='back'||(S.cblind&&S.isl.cz&&S.isl.cz!='none')))&&(VIEW=='r'||S.rhas),bx=el('oth'),pl=el('picl');      // 뒤쪽에 칸(수납 · 코너 장)이 있을 때만 나온다
  bx.style.display=on?'':'none';pl.style.display=on?'':'none';if(!on)return;
  var R=VIEW=='r';pl.innerHTML=(R?'<b>뒤쪽 (거실 쪽)</b>':'<b>앞쪽 (주방 쪽)</b>')+' — 지금 고치는 쪽';
  el('othl').innerHTML=(R?'<b>앞쪽 (주방 쪽)</b>':'<b>뒤쪽 (거실 쪽)</b>')+' — 이 그림을 누르면 이쪽 칸을 고칩니다';
  var O=S.oth||{parts:[],cells:[]},W=S.w,H=S.h,k=Math.min(630/W,66/H),x0=(672-W*k)/2,by=88,ty=by-H*k,o='';
  o+='<rect x="0" y="0" width="672" height="104" rx="8" fill="#eceef2"/><rect x="0" y="'+by+'" width="672" height="16" fill="#d9d2c4"/>';
  var col={backp:'#dedbd2',wfall:'#f6f5f1',apron:'#f6f5f1',chan:'#9a9a9c',door:'#ebe9e3',fill:'#ebe9e3',ep:'#e1dfd8',kick:'#d0cec7',top:'#f6f5f1'};
  (O.parts||[]).forEach(function(p){var c=col[p[0]];if(!c||(p[0]=='backp'&&R))return;o+='<rect x="'+(x0+p[1]*k)+'" y="'+(by-p[6]*k)+'" width="'+((p[2]-p[1])*k)+'" height="'+((p[6]-p[5])*k)+'" fill="'+c+'" stroke="#5d6877" stroke-width="0.6"/>';});
  var cs=(O.cells||[]).filter(function(c){return c.t!='gap';});
  cs.forEach(function(c){o+='<text x="'+(x0+(c.x0+c.x1)/2*k)+'" y="'+(ty-5)+'" font-size="10.5" font-weight="bold" fill="#1f64d6" text-anchor="middle">'+((c.x1-c.x0)*k<60?'':(TYPES[c.t]||'')+' ')+Math.round(c.x1-c.x0)+'</text>';});
  if(!(O.parts||[]).length)o+='<rect x="'+x0+'" y="'+ty+'" width="'+(W*k)+'" height="'+(H*k)+'" fill="#f6f5f1" stroke="#8a93a1" stroke-dasharray="4 3"/>';
  if(!cs.length)o+='<text x="336" y="'+(ty+H*k/2+4)+'" font-size="11.5" fill="#6a7483" text-anchor="middle">'+(R?'칸 없음':'뒤쪽에 수납 칸이 없습니다 (1번에서 수납장 · 의자 + 수납을 고르면 생깁니다)')+'</text>';
  el('pic2').innerHTML=o;
  bx.onclick=function(){send();VIEW=R?'f':'r';sel=-1;};}      // 지금 보던 쪽 그대로 먼저 보내고 나서 고치는 쪽을 바꾼다 (바꾼 뒤에 보내면 앞·뒤 칸 목록이 서로 덮어써진다)
function el(i){return document.getElementById(i);}
function send(){sketchup.change(JSON.stringify({mods:(VIEW=='r'?S.fm:S.mods),rmods:(VIEW=='r'&&S.rst?S.mods:undefined),kick_h:parseFloat(el('kick_h').value)||100,top_t:parseFloat(el('top_t').value)||12,ep_l:el('ep_l').checked?1:0,ep_r:el('ep_r').checked?1:0,back:el('back').checked?1:0,nk:S.nk?1:0,nc:S.nc?1:0,isl:S.isl||null,dish:el('dish').value,sink:el('sink').value,faucet:el('faucet').value,robo:el('robo').value}));}
// 초기화: 넣어 둔 칸만 전부 뺀다. 걸레받이·상판 두께·EP·백판·싱크볼·수전 같은 설정은 건드리지 않는다
function resetCells(){S.mods=[];sel=-1;send();}
function cells(){return (S.cells||[]).filter(function(c){return c.t!='gap';});}
function fixed(i){return S.found&&S.mods[i]&&S.mods[i].t=='dish';}
function selbar(){var b=el('selbar'),m=S.mods[sel];
  if(!m){b.innerHTML='<span class="tip">그림에서 칸을 누르면 폭·문짝·서랍 단수를 바꾸거나 뺄 수 있습니다. 칸을 잡아 끌면 자리가 바뀌고, 칸 사이 선을 잡아 끌면 폭이 바뀝니다.</span>';return;}
  var c=cells()[sel],now=(c&&!S.fake)?Math.round(c.x1-c.x0):'',h='<span class="nm">'+(sel+1)+'번 '+TYPES[m.t]+' '+now+'</span>';
  if(m.t=='dish'){h+='<span class="tip">'+(S.found?'놓여 있는 식기세척기 (자리 고정)':'폭 600 고정')+'</span>';}
  else{h+='<b>폭</b>';(PRE[m.t]||[0]).forEach(function(w){h+='<button data-w="'+w+'" class="'+((m.w||0)==w?'on':'')+'">'+(w?w:'자동')+'</button>';});
    h+='<input type="number" id="wfree" min="0" step="10" placeholder="직접" value="'+(m.w>0&&(PRE[m.t]||[]).indexOf(m.w)<0?m.w:'')+'">';}
  if(m.t=='door'||m.t=='sink'||m.t=='robo'){h+='<span class="sep"></span><b>문</b><button data-dn="0" class="'+(!m.dn?'on':'')+'">자동</button><button data-dn="1" class="'+(m.dn==1?'on':'')+'">1짝</button><button data-dn="2" class="'+(m.dn==2?'on':'')+'">2짝</button>'+(m.t=='sink'?'<button data-dn="3" class="'+(m.dn==3?'on':'')+'">3짝</button>':'')+'';}
  if(m.t=='drawer'||m.t=='cook'){h+='<span class="sep"></span><b>서랍</b><button data-n="2" class="'+(m.n==2?'on':'')+'">2단</button><button data-n="3" class="'+(m.n==2?'':'on')+'">3단</button>';}
  if(!fixed(sel)){h+='<span class="sep"></span><button class="del" data-x="1">빼기</button>';}
  b.innerHTML=h;
  Array.prototype.forEach.call(b.querySelectorAll('button'),function(x){x.onclick=function(){
    if(x.getAttribute('data-x')){S.mods.splice(sel,1);sel=-1;send();return;}
    if(x.getAttribute('data-n')){m.n=+x.getAttribute('data-n');send();return;}
    if(x.getAttribute('data-dn')!==null){m.dn=+x.getAttribute('data-dn');send();return;}
    m.w=parseFloat(x.getAttribute('data-w'))||0;send();};});
  var f=el('wfree');if(f)f.onchange=function(){m.w=parseFloat(f.value)||0;send();};}
function pic(){var o='',W=S.w,H=S.h,k=Math.min(630/W,215/H),x0=(672-W*k)/2,by=258,ty=by-H*k;G={k:k,x0:x0};
  o+='<rect x="0" y="0" width="672" height="290" rx="8" fill="#eceef2"/><rect x="0" y="'+by+'" width="672" height="32" fill="#d9d2c4"/>';
  var col={backp:'#dedbd2',wfall:'#f6f5f1',apron:'#f6f5f1',chan:'#9a9a9c',door:'#ebe9e3',fill:'#ebe9e3',ep:'#e1dfd8',kick:'#d0cec7',top:'#f6f5f1'};
  (S.parts||[]).forEach(function(p){var c=col[p[0]];if(!c||(p[0]=='backp'&&VIEW!='r'))return;o+='<rect x="'+(x0+p[1]*k)+'" y="'+(by-p[6]*k)+'" width="'+((p[2]-p[1])*k)+'" height="'+((p[6]-p[5])*k)+'" fill="'+c+'" stroke="#5d6877" stroke-width="0.8"/>';});
  (S.cells||[]).forEach(function(c){if(c.t=='robo'&&c.nh){o+='<rect x="'+(x0+(c.x0+18)*k)+'" y="'+(by-c.nh*k)+'" width="'+((c.x1-c.x0-36)*k)+'" height="'+(c.nh*k)+'" fill="#3a3d44"/><text x="'+(x0+(c.x0+c.x1)/2*k)+'" y="'+(by-c.nh*k/2+4)+'" font-size="10" fill="#fff" text-anchor="middle">로봇청소기</text>';}});
  (S.ds||[]).forEach(function(d){o+='<rect x="'+(x0+(d.x0+1)*k)+'" y="'+(by-d.h*k)+'" width="'+((d.x1-d.x0-2)*k)+'" height="'+((d.h-110)*k)+'" fill="#ece8de" stroke="#17844f" stroke-width="1.5"/><rect x="'+(x0+(d.x0+1)*k)+'" y="'+(by-(d.h-22)*k)+'" width="'+((d.x1-d.x0-2)*k)+'" height="'+(60*k)+'" fill="#e2ddd0" stroke="#17844f" stroke-width="0.8"/>';
    o+='<text x="'+(x0+d.xc*k)+'" y="'+(by-d.h*k/2)+'" font-size="12" font-weight="bold" fill="#17844f" text-anchor="middle">식기세척기</text>';});
  if(S.bowl){o+='<rect x="'+(x0+S.bowl.x0*k)+'" y="'+(ty-5)+'" width="'+((S.bowl.x1-S.bowl.x0)*k)+'" height="5" fill="#9aa0a8"/><text x="'+(x0+(S.bowl.x0+S.bowl.x1)/2*k)+'" y="'+(ty-25)+'" font-size="11" fill="#4a5564" text-anchor="middle">싱크볼 '+Math.round(S.bowl.x1-S.bowl.x0+40)+'</text>';}
  (S.cooks||[]).forEach(function(c){o+='<rect x="'+(x0+(c.xc-c.w/2)*k)+'" y="'+(ty-4)+'" width="'+(c.w*k)+'" height="4" fill="#22252b"/><text x="'+(x0+c.xc*k)+'" y="'+(ty-25)+'" font-size="11" fill="#4a5564" text-anchor="middle">인덕션 '+Math.round(c.w)+' 가운데</text>';});
  if(S.fake){cells().forEach(function(c){o+='<rect x="'+(x0+c.x0*k+1)+'" y="'+ty+'" width="'+((c.x1-c.x0)*k-2)+'" height="'+(H*k)+'" fill="#fbeeee" stroke="#c0392b" stroke-width="1.2" stroke-dasharray="5 3"/><text x="'+(x0+(c.x0+c.x1)/2*k)+'" y="'+(ty+H*k/2+4)+'" font-size="11" font-weight="bold" fill="#c0392b" text-anchor="middle">'+(TYPES[c.t]||'')+'</text>';});
    o+='<text x="336" y="'+(ty-12)+'" font-size="12" font-weight="bold" fill="#c0392b" text-anchor="middle">칸이 다 안 들어갑니다 — 뺄 칸을 누르고 Delete (또는 빼기)</text>';}
  (S.cells||[]).forEach(function(c){if(S.fake)return;var cx=x0+(c.x0+c.x1)/2*k,sm=(c.x1-c.x0)*k<70;o+='<text x="'+cx+'" y="'+(ty-9)+'" font-size="'+(sm?10:12)+'" font-weight="bold" fill="'+(c.t=='dish'?'#17844f':'#1f64d6')+'" text-anchor="middle">'+(sm?'':(TYPES[c.t]||'마감판')+' ')+Math.round(c.x1-c.x0)+'</text>';});
  var sc=cells()[sel];if(sc){o+='<rect x="'+(x0+sc.x0*k)+'" y="'+ty+'" width="'+((sc.x1-sc.x0)*k)+'" height="'+(H*k)+'" fill="#1f64d6" fill-opacity="0.10" stroke="#1f64d6" stroke-width="2.5" style="pointer-events:none"/>';}
  o+='<text x="336" y="'+(by+20)+'" font-size="12" font-weight="bold" fill="#4a5564" text-anchor="middle">'+(VIEW=='r'?'거실 쪽에서 본 모습 · ':'')+'전체 '+Math.round(W)+' · 상판 윗면 높이 '+Math.round(H)+' · 깊이 '+Math.round(S.d)+'</text>';
  o+='<rect id="mk" x="0" y="'+ty+'" width="0" height="'+(H*k)+'" fill="#f08c1e" fill-opacity="0.22" stroke="#f08c1e" stroke-width="2" style="display:none;pointer-events:none"/>';
  o+='<text id="mkt" x="0" y="'+(ty-40)+'" font-size="13" font-weight="bold" fill="#d9730d" text-anchor="middle" style="display:none;pointer-events:none"></text>';
  (S.parts||[]).forEach(function(p){if(p[0]!='door'||p[2]-p[1]<80||p[6]-p[5]<60)return;o+='<text x="'+(x0+(p[1]+p[2])/2*k)+'" y="'+(by-(p[5]+p[6])/2*k+(p[6]-p[5]>400?-14:4))+'" font-size="10.5" font-weight="bold" fill="#1857c2" text-anchor="middle" style="pointer-events:none">'+Math.round(p[2]-p[1])+'</text>';});
  el('pic').innerHTML=o;}
// 아일랜드: 바의자 자리 · 옆 마감 고르기와, 위에서 본 그림 (문 쪽이 아래)
function islBar(){if(S.isl&&S.isl.low&&VIEW=='r'){var q2=el('lkc'),J=S.isl;      // 거실 쪽을 보고 있을 때: 이 자리의 목찬넬 버튼이 거실 쪽(뒤 장) 것이 된다
    q2.innerHTML='<b>거실 쪽 목찬넬</b><button data-c="0" class="'+(J.rnc?'':'on')+'">있음</button><button data-c="1" class="'+(J.rnc?'on':'')+'">없음</button>';
    Array.prototype.forEach.call(q2.querySelectorAll('button'),function(x){x.onclick=function(){J.rnc=x.getAttribute('data-c')=='1';send();};});}
  else if(!S.isl||S.isl.low){var q=el('lkc');q.innerHTML='<b>걸레받이</b><button data-k="0" class="'+(S.nk?'':'on')+'">있음</button><button data-k="1" class="'+(S.nk?'on':'')+'">없음</button><span class="sep"></span><b>목찬넬</b><button data-c="0" class="'+(S.nc?'':'on')+'">있음</button><button data-c="1" class="'+(S.nc?'on':'')+'">없음</button>';
    Array.prototype.forEach.call(q.querySelectorAll('button'),function(x){x.onclick=function(){if(x.getAttribute('data-k')!==null)S.nk=x.getAttribute('data-k')=='1';else S.nc=x.getAttribute('data-c')=='1';send();};});if(!S.isl)return;}
  var I=S.isl,L=S.lay||{},h='';if(I.seat=='door'){I.seat='back';I.rw=0;I.sd=I.bd;}
  // 1 모양: 뒤쪽을 어떻게 쓸지 그림 한 줄에서 바로 고른다 (뒤 막음 / 의자 자리 / 수납장 / 의자 + 수납 / 왼쪽 끝 자리 / 오른쪽 끝 자리)
  var full=Math.round(L.full||0),rw=(L.rw===undefined||L.rw===null)?full:Math.round(L.rw),rk=rw>=full?'seat':(rw<=0?'store':'mix');
  if(L.rw===undefined||L.rw===null){var iw=+I.rw;rk=(I.rw===null||I.rw===undefined||iw<0)?'seat':(iw===0?'store':'mix');if(rk=='mix')rw=Math.round(iw);}      // 계산이 안 된 상태(오류)에서도 고른 것이 그대로 보이게
  var cur=I.seat=='back'?rk:I.seat,cd='';
  (I.low?['none','seat','store','mix']:['none','seat','store','mix','l','r']).forEach(function(q){cd+='<button data-shape="'+q+'" class="'+(cur==q?'on':'')+'">'+SHAPE[q][1]+SHAPE[q][0]+'</button>';});
  el('shape').innerHTML=cd;
  Array.prototype.forEach.call(el('shape').querySelectorAll('button'),function(x){x.onclick=function(){var q=x.getAttribute('data-shape');
    if(q=='none'||q=='l'||q=='r'){I.seat=q;send();return;}
    var f2=Math.round((S.lay||{}).full||0)||Math.round(S.w||0);I.seat='back';
    I.rw=q=='seat'?-1:(q=='store'?0:Math.max(300,Math.min(Math.floor((f2-400)/100)*100,Math.round(f2/200)*100)));
    if(q!='seat'&&(+I.sd||0)<280)I.sd=280;      // 수납장이 들어가려면 뒤쪽 깊이가 280 이상이어야 한다 → 알아서 280 으로 올린다
    send();};});
  if(I.seat=='back'){
    if(rk=='mix')h+='<b>의자 자리 폭</b><button data-rw="-1">−100</button><span class="nm" style="min-width:64px;text-align:center;font-weight:bold;color:#1f64d6">'+rw+'</span><button data-rw="1">+100</button>';
    if(rw>0&&rw<full)h+='<span class="sep"></span><b>자리</b><button data-rs="l" class="'+(I.rs!='r'?'on':'')+'">왼쪽</button><button data-rs="r" class="'+(I.rs=='r'?'on':'')+'">오른쪽</button>';
    h+=(h?'<span class="sep"></span>':'')+'<b>뒤쪽 깊이</b><input type="number" id="seatv" step="10" min="150" max="600" value="'+I.sd+'">';
    if(rk!='seat')h+='<span style="color:#6a7483">수납 칸은 아래 2번의 [뒤쪽] 그림을 눌러 고칩니다</span>';}
  if(I.low&&(S.cblind||S.cbutt)){var cz=I.cz||'none';h+='<div style="flex-basis:100%;height:0"></div><b>코너(멍장) 거실 쪽</b>';[['none','없음'],['door','문장'],['robo','로봇청소기장']].forEach(function(q){h+='<button data-cz="'+q[0]+'" class="'+(cz==q[0]?'on':'')+'">'+q[1]+'</button>';});if(!S.cblind)h+='<span style="color:#6a7483">옆 다리를 만들 때 들어갑니다</span>';}
  if(I.seat=='l'||I.seat=='r')h+='<b>자리 폭</b><input type="number" id="seatv" step="100" min="300" max="2500" value="'+I.sw+'">';
  el('seatbar').innerHTML=h;
  var g='<b>옆 마감</b>';[['wf','상판 내림'],['ep','EP'],['none','없음']].forEach(function(q){g+='<button data-d="'+q[0]+'" class="'+(I.side==q[0]?'on':'')+'">'+q[1]+'</button>';});
  el('sidebar').innerHTML=g;el('sidebar').style.display=I.low?'none':'flex';
  if(I.low){el('kcbar').innerHTML='';}else{
  var R=VIEW=='r',cn=R?I.rnc:I.nc;      // 목찬넬은 보는 쪽마다 따로 (주방 쪽 · 거실 쪽). 거실 쪽은 걸레받이가 없으므로 걸레받이 버튼은 주방 쪽에서만
  el('kcbar').innerHTML=(R?'<b>거실 쪽</b>':'<b>주방 쪽</b><span class="sep"></span><b>걸레받이</b><button data-k="0" class="'+(I.nk?'':'on')+'">있음</button><button data-k="1" class="'+(I.nk?'on':'')+'">없음</button>')+'<span class="sep"></span><b>목찬넬</b><button data-c="0" class="'+(cn?'':'on')+'">있음</button><button data-c="1" class="'+(cn?'on':'')+'">없음</button>'+(R?'<span style="color:#8a93a1">걸레받이는 없이 내려옵니다</span>':'');
  Array.prototype.forEach.call(el('kcbar').querySelectorAll('button'),function(x){x.onclick=function(){if(x.getAttribute('data-k')!==null)I.nk=x.getAttribute('data-k')=='1';else if(R)I.rnc=x.getAttribute('data-c')=='1';else I.nc=x.getAttribute('data-c')=='1';send();};});}
  Array.prototype.forEach.call(el('seatbar').querySelectorAll('button'),function(x){x.onclick=function(){
    if(x.getAttribute('data-rs')){I.rs=x.getAttribute('data-rs');send();return;}
    if(x.getAttribute('data-cz')){I.cz=x.getAttribute('data-cz');send();return;}
    var by=+x.getAttribute('data-rw'),full=Math.round((S.lay||{}).full||0),cur=(S.lay&&S.lay.rw!==null&&S.lay.rw!==undefined)?Math.round(S.lay.rw):full;
    // 100 단위로: 전체에서 줄이면 전체보다 작은 가장 큰 100 단위부터, 늘리다 전체를 넘으면 전체
    var nx=by<0?(cur>=full?Math.floor((full-1)/100)*100:cur-100):cur+100;if(by<0&&cur>=full&&full-nx<400)nx=Math.floor((full-400)/100)*100;
    if(nx<=0)nx=0;I.rw=(nx>=full||full-nx<318)?-1:nx;send();};});
  Array.prototype.forEach.call(el('sidebar').querySelectorAll('button'),function(x){x.onclick=function(){I.side=x.getAttribute('data-d');send();};});
  var v=el('seatv');if(v)v.onchange=function(){var n=parseFloat(v.value)||0;if(I.seat=='back')I.sd=Math.min(600,Math.max(150,n));else I.sw=Math.min(2500,Math.max(300,n));send();};}
function plan(){var fb=el('flipbar');if(fb)fb.style.display=(S.isl&&!S.isl.low)?'flex':'none';if(!S.isl)return;var L=S.lay,W=S.w,D=S.d,k=Math.min(240/W,62/D),x0=(290-W*k)/2,y0=34,o='';
  function stool(cx,cy){return '<circle cx="'+cx+'" cy="'+cy+'" r="'+Math.max(5,170*k)+'" fill="#c9a27a" stroke="#8a6a48" stroke-width="1"/>';}
  function has(v){return v!==null&&v!==undefined;}
  o+='<rect x="0" y="0" width="290" height="130" rx="8" fill="#eceef2"/>';
  if(L){var n,i,t='',bk=L.sdp>0?L.sdp+18:0;
    if(has(L.s0)){n=Math.max(1,Math.floor((L.s1-L.s0)/600));for(i=0;i<n;i++)o+=stool(x0+(L.s0+(L.s1-L.s0)*(i+0.5)/n)*k,y0+Math.max(0,L.sdp-260)*k);}
    if(L.swl+L.swr>0){var a=L.swl>0?L.st:L.xb+18,b=L.swl>0?L.xa-18:W-L.st;n=Math.max(1,Math.floor((b-a)/600));for(i=0;i<n;i++){var cx=x0+(a+(b-a)*(i+0.5)/n)*k;o+=stool(cx,y0-60*k)+stool(cx,y0+(D+60)*k);}}
    o+='<rect x="'+x0+'" y="'+y0+'" width="'+(W*k)+'" height="'+(D*k)+'" fill="#f6f5f1" fill-opacity="0.82" stroke="#5d6877" stroke-width="1.2"/>';
    o+='<rect x="'+(x0+L.xa*k)+'" y="'+(y0+bk*k)+'" width="'+((L.xb-L.xa)*k)+'" height="'+((D-bk)*k)+'" fill="#dfe6f3" stroke="#1f64d6" stroke-width="1" stroke-dasharray="4 3"/>';
    o+='<text x="'+(x0+(L.xa+L.xb)/2*k)+'" y="'+(y0+(bk+(D-bk)/2)*k+4)+'" font-size="11" font-weight="bold" fill="#1857c2" text-anchor="middle">앞 장 '+Math.round(L.xb-L.xa)+' × '+Math.round(D-bk)+'</text>';
    if(has(L.g0)){o+='<rect x="'+(x0+L.g0*k)+'" y="'+y0+'" width="'+((L.g1-L.g0)*k)+'" height="'+(L.sdp*k)+'" fill="#e9e2f3" stroke="#6a46b4" stroke-width="1" stroke-dasharray="4 3"/><text x="'+(x0+(L.g0+L.g1)/2*k)+'" y="'+(y0+L.sdp*k/2+4)+'" font-size="10" font-weight="bold" fill="#6a46b4" text-anchor="middle">수납 '+Math.round(L.g1-L.g0)+'</text>';}
    (L.cz||[]).forEach(function(c){o+='<rect x="'+(x0+c[0]*k)+'" y="'+y0+'" width="'+((c[1]-c[0])*k)+'" height="'+((D-80)*k)+'" fill="#ffe2bd" stroke="#d9730d" stroke-width="1.2"/><text x="'+(x0+(c[0]+c[1])/2*k)+'" y="'+(y0+(D-80)*k/2+4)+'" font-size="10" font-weight="bold" fill="#a04e00" text-anchor="middle">코너</text>';});
    if(L.st>0){var q0=has(L.sx0)?L.sx0:0,q1=has(L.sx1)?L.sx1:W;var u0=L.sy0||0,u1=L.sy1||0;o+='<rect x="'+(x0+q0*k)+'" y="'+(y0+u0*k)+'" width="'+Math.max(2,L.st*k)+'" height="'+((D-u0)*k)+'" fill="#8a93a1"/><rect x="'+(x0+q1*k-Math.max(2,L.st*k))+'" y="'+(y0+u1*k)+'" width="'+Math.max(2,L.st*k)+'" height="'+((D-u1)*k)+'" fill="#8a93a1"/>';}
    if(L.notch){var N=L.notch,ix=N.x0<1?N.x1:N.x0,id=N.da<1?N.db:N.da;      // 단이 진 박스: 상판이 없는 네모를 바탕색으로 덮고 꺾인 선을 그린다
      o+='<rect x="'+(x0+N.x0*k-1)+'" y="'+(y0+N.da*k-1)+'" width="'+((N.x1-N.x0)*k+2)+'" height="'+((N.db-N.da)*k+2)+'" fill="#eceef2"/>';
      o+='<path d="M'+(x0+ix*k)+' '+(y0+N.da*k)+' V'+(y0+N.db*k)+' M'+(x0+N.x0*k)+' '+(y0+id*k)+' H'+(x0+N.x1*k)+'" fill="none" stroke="#5d6877" stroke-width="1.2"/>';}
    if(has(L.s0))t='의자 자리 '+Math.round(L.s1-L.s0)+(has(L.g0)?' + 수납 '+Math.round(L.g1-L.g0):'')+' (뒤쪽 깊이 '+Math.round(L.sdp)+')';
    else if(has(L.g0))t='뒤쪽 전체 수납 (깊이 '+Math.round(L.sdp)+')';
    if(L.swl+L.swr>0)t=(L.swl>0?'왼쪽':'오른쪽')+' 끝 자리 '+Math.round(L.swl+L.swr)+' (통 없이 상판만)';
    if(t)o+='<text x="145" y="14" font-size="10.5" fill="#8a6a48" font-weight="bold" text-anchor="middle">'+t+'</text>';
  }else{o+='<rect x="'+x0+'" y="'+y0+'" width="'+(W*k)+'" height="'+(D*k)+'" fill="#f6f5f1" stroke="#5d6877"/>';}
  o+='<text x="145" y="'+(y0+D*k+24)+'" font-size="10.5" fill="#4a5564" text-anchor="middle">▲ 위에서 본 모습 · 위쪽이 거실, 아래쪽이 주방(문)</text>';
  el('plan').innerHTML=o;}
function cellAt(px){var r=el('pic').getBoundingClientRect(),x=(px-r.left)*(672/r.width),cs=cells();
  for(var i=0;i<cs.length;i++){if(x>=G.x0+cs[i].x0*G.k&&x<G.x0+cs[i].x1*G.k)return {i:i,c:cs[i]};}return null;}
var edge=null;
// 칸을 끌어 옮길 때 들어갈 자리: 마우스가 있는 칸의 왼쪽 반이면 그 칸 앞, 오른쪽 반이면 그 칸 뒤. lx = 그 자리(칸 사이)의 가로 위치 · to = 옮긴 뒤의 순서
function dropAt(px){var h=cellAt(px);if(!h||drag===null)return null;var x=px2x(px),mid=G.x0+(h.c.x0+h.c.x1)/2*G.k,pos=x<mid?h.i:h.i+1;
  return {lx:pos==h.i?h.c.x0:h.c.x1,to:pos>drag?pos-1:pos};}
function px2x(px){var r=el('pic').getBoundingClientRect();return (px-r.left)*(672/r.width);}
// 칸 사이 경계선 근처인가 (왼쪽 칸의 번호를 돌려준다). 식기세척기 칸의 폭은 못 바꾼다
function edgeAt(px){if(S.fake)return -1;var x=px2x(px),cs=cells();for(var i=0;i<cs.length-1;i++){if(Math.abs(x-(G.x0+cs[i].x1*G.k))<=5&&Math.abs(cs[i].x1-cs[i+1].x0)<1&&S.mods[i].t!='dish')return i;}return -1;}
function edgeW(px,i){var c=cells()[i],mm=(px2x(px)-G.x0)/G.k;return Math.max(150,Math.round((mm-c.x0)/10)*10);}
function showEdge(px,i){var mk=el('mk'),c=cells()[i],w=edgeW(px,i);if(!mk)return;mk.setAttribute('x',G.x0+(c.x0+w)*G.k-1.5);mk.setAttribute('width',3);mk.style.display='';
  var t=el('mkt');if(t){t.setAttribute('x',G.x0+(c.x0+w)*G.k);t.textContent=TYPES[c.t]+' '+w;t.style.display='';}}
el('pic').style.cursor='grab';
el('pic').onmousedown=function(e){var g=edgeAt(e.clientX);if(g>=0){edge=g;e.preventDefault();return;}
  var h=cellAt(e.clientX);if(!h){sel=-1;pic();selbar();return;}drag=h.i;el('pic').style.cursor='grabbing';e.preventDefault();};
document.onmousemove=function(e){
  if(edge!==null){showEdge(e.clientX,edge);return;}
  if(drag===null){el('pic').style.cursor=edgeAt(e.clientX)>=0?'col-resize':'grab';return;}
  var d=dropAt(e.clientX),mk=el('mk');if(!mk)return;
  if(d&&d.to!=drag&&!fixed(drag)){mk.setAttribute('x',G.x0+d.lx*G.k-2);mk.setAttribute('width',4);mk.style.display='';}else{mk.style.display='none';}};
document.onmouseup=function(e){
  if(edge!==null){var i=edge;edge=null;S.mods[i].w=edgeW(e.clientX,i);sel=i;send();return;}
  if(drag===null)return;var d=dropAt(e.clientX),i=drag;drag=null;el('pic').style.cursor='grab';
  if(d&&d.to!=i&&!fixed(i)){var m=S.mods.splice(i,1)[0];S.mods.splice(d.to,0,m);sel=d.to;send();}else{sel=i;pic();selbar();}};
function viewBar(){el('viewbar').style.display='none';}      // 보는 쪽 버튼은 없앴다 — 2번 칸 밑의 작은 그림(other)을 누르면 바뀐다
var SENT=false;function mk(){if(SENT)return;SENT=true;sketchup.apply();setTimeout(function(){SENT=false;},1500);}
function setState(s){S=s;S.fm=s.mods;if(!S.isl||(S.isl.low&&S.isl.seat!='back'&&!(S.cblind&&S.isl.cz&&S.isl.cz!='none')))VIEW='f';S.rst=!!(S.lay&&S.lay.g0!==null&&S.lay.g0!==undefined);
  S.rhas=(s.rcells||[]).some(function(c){return c.t!='gap';});
  S.oth=VIEW=='r'?{parts:s.parts||[],cells:s.cells||[]}:{parts:s.rparts||[],cells:s.rcells||[]};      // 지금 고치지 않는 쪽 (밑에 작게 보여 준다)
  if(VIEW=='r'){S.mods=S.rst?(s.rmods||[]):[];S.cells=s.rcells||[];S.parts=s.rparts||[];S.ds=[];S.bowl=null;S.cooks=[];S.found=0;}
  el('islbox').style.display=S.isl?'':'none';el('n2').textContent=S.isl?'2':'1';el('n3').textContent=S.isl?'3':'2';
  viewBar();addBar();if(sel>=s.mods.length)sel=-1;
  if((s.found||0)!=FOUND){FOUND=s.found||0;addBar();}
  S.fake=false;if(s.error&&!(s.cells||[]).length&&s.mods.length){var fw=s.w/s.mods.length;S.cells=s.mods.map(function(m,i){return {t:m.t,x0:i*fw,x1:(i+1)*fw};});S.fake=true;}
  el('size').textContent=s.ghost?'예시 크기 — 박스 앞면을 클릭하면 그 자리에 만듭니다':'박스 '+Math.round(s.w)+' × '+Math.round(s.h)+' × '+Math.round(s.d);el('fnd').textContent=s.found?'· 박스 안의 식기세척기 '+s.found+'대에 맞춥니다':'';
  if(document.activeElement!==el('kick_h'))el('kick_h').value=s.kick_h;if(document.activeElement!==el('top_t'))el('top_t').value=s.top_t;
  el('ep_l').checked=s.ep_l;el('ep_r').checked=s.ep_r;el('back').checked=!!s.back;
  el('dishwrap').style.display=(s.dishes.length&&!s.found)?'':'none';
  el('dish').innerHTML=s.dishes.map(function(d){return '<option value="'+d.id+'"'+(d.id==s.dish?' selected':'')+'>'+d.name+'</option>';}).join('');
  el('faucet').innerHTML='<option value="none">없음</option>'+(s.faucets||[]).map(function(n){var q=String(n).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/"/g,'&quot;');return '<option value="'+q+'"'+(n==s.faucet?' selected':'')+'>'+q+'</option>';}).join('');
  el('sink').innerHTML='<option value="none">없음</option>'+s.sinks.map(function(d){return '<option value="'+d.id+'"'+(d.id==s.sink?' selected':'')+'>'+d.name+'</option>';}).join('');
  el('robowrap').style.display=(s.robos.length&&s.mods.some(function(m){return m.t=='robo';}))?'':'none';
  el('robo').innerHTML=s.robos.map(function(d){return '<option value="'+d.id+'"'+(d.id==s.robo?' selected':'')+'>'+d.name+'</option>';}).join('')+'<option value="none"'+(s.robo=='none'?' selected':'')+'>넣지 않음 (자리만)</option>';
  var n='';if(s.error)n+='<div class="err">'+s.error+'</div>';(s.notes||[]).forEach(function(t){n+='<div>· '+t+'</div>';});el('notes').innerHTML=n;
  pic();selbar();islBar();plan();other();}
function addBar(){if(VIEW=='r'&&!S.rst&&S.lay&&S.lay.cz&&S.lay.cz.length){el('add').innerHTML='<span style="color:#8a93a1">코너 장의 종류(문장 · 로봇청소기장)는 위 1번 [모양]의 [코너(멍장) 거실 쪽]에서 고릅니다.</span>';return;}
if(VIEW=='r'&&!S.rst){el('add').innerHTML='<span style="color:#8a93a1">뒤쪽에 수납이 없습니다. 위 1번 [모양]에서 수납장(또는 의자 + 수납)을 고르면 여기서 칸을 고를 수 있습니다.</span>';return;}var h='<b>칸 넣기</b>';for(var t in TYPES){if(t=='dish'&&FOUND>0)continue;if(VIEW=='r'&&!/^(door|drawer|mang|robo)$/.test(t))continue;h+='<button data-t="'+t+'">+ '+TYPES[t]+'</button>';}el('add').innerHTML=h;
  Array.prototype.forEach.call(el('add').querySelectorAll('button'),function(x){x.onclick=function(){if(S.mods.length>=12)return;var t=x.getAttribute('data-t');S.mods.push({t:t,w:NEW[t]||0,n:3,dn:0});sel=S.mods.length-1;send();};});}
(function(){
  ['kick_h','top_t','ep_l','ep_r','back','dish','sink','faucet','robo'].forEach(function(i){el(i).onchange=send;});})();
setState(#{state(tool).to_json});
</script></body></html>
        HTML
      end

      def self.store(json)
        v = begin
          JSON.parse(json.to_s)
        rescue StandardError
          {}
        end
        if v['mods'].is_a?(Array)
          list = v['mods'].select { |m| m.is_a?(Hash) && TYPES.key?(m['t'].to_s) }.first(12).map { |m| { 't' => m['t'].to_s, 'w' => m['w'].to_f.round(1), 'n' => m['n'].to_i == 2 ? 2 : 3, 'dn' => [[m['dn'].to_i, 0].max, 3].min } }
          Sketchup.write_default(DICT, Lower.pk('lower_mods'), list.to_json.tr('"', "'"))
        end
        if Lower.isl? && (rm = v['rmods'] || (v['isl'].is_a?(Hash) ? v['isl']['rm'] : nil)).is_a?(Array)
          Sketchup.write_default(DICT, 'isl_rmods', Lower.rear_list(rm).map { |m| { 't' => m[:t], 'w' => m[:w].round(1), 'n' => m[:n], 'dn' => m[:dn] } }.to_json.tr('"', "'"))
        end
        if Lower.isl? && (iv = v['isl']).is_a?(Hash)
          Sketchup.write_default(DICT, 'isl_seat', iv['seat'].to_s) if %w[none back door l r].include?(iv['seat'].to_s)
          Sketchup.write_default(DICT, 'isl_side', iv['side'].to_s) if %w[wf ep none].include?(iv['side'].to_s)
          Sketchup.write_default(DICT, 'isl_seat_d', iv['sd'].to_f) if iv['sd'].to_f >= 150.0 && iv['sd'].to_f <= 600.0
          Sketchup.write_default(DICT, 'isl_seat_w', iv['sw'].to_f) if iv['sw'].to_f >= 300.0 && iv['sw'].to_f <= 2500.0
          Sketchup.write_default(DICT, 'isl_back_d', iv['bd'].to_f) if iv['bd'].to_f >= 280.0 && iv['bd'].to_f <= 600.0
          Sketchup.write_default(DICT, 'isl_rw', iv['rw'].nil? ? -1 : iv['rw'].to_f) if iv.key?('rw')
          Sketchup.write_default(DICT, 'isl_rs', iv['rs'].to_s == 'r' ? 'r' : 'l') if iv.key?('rs')
          Sketchup.write_default(DICT, 'isl_nokick', [true, 1, '1'].include?(iv['nk']) ? 1 : 0) if iv.key?('nk')
          Sketchup.write_default(DICT, 'isl_rnochan', [true, 1, '1'].include?(iv['rnc']) ? 1 : 0) if iv.key?('rnc')
          Sketchup.write_default(DICT, 'isl_nochan', [true, 1, '1'].include?(iv['nc']) ? 1 : 0) if iv.key?('nc')
        end
        if !Lower.isl? && (iv = v['isl'] || v['rear']).is_a?(Hash)
          Sketchup.write_default(DICT, 'lower_rear', (iv.key?('seat') ? iv['seat'].to_s == 'back' : true) ? 'back' : 'none') if iv.key?('seat') || v['rear'].is_a?(Hash)
          Sketchup.write_default(DICT, 'lower_cz', %w[door robo].include?(iv['cz'].to_s) ? iv['cz'].to_s : 'none') if iv.key?('cz') || v['rear'].is_a?(Hash)
          Sketchup.write_default(DICT, 'lower_rear_d', iv['sd'].to_f) if iv['sd'].to_f >= 150.0 && iv['sd'].to_f <= 600.0
          Sketchup.write_default(DICT, 'lower_rw', iv['rw'].nil? ? -1 : iv['rw'].to_f) if iv.key?('rw')
          Sketchup.write_default(DICT, 'lower_rs', iv['rs'].to_s == 'r' ? 'r' : 'l') if iv.key?('rs')
          Sketchup.write_default(DICT, 'lower_rnochan', [true, 1, '1'].include?(iv['rnc']) ? 1 : 0) if iv.key?('rnc')
        elsif !Lower.isl? && v.key?('top_t') && v.key?('nk') && !v.key?('isl')      # 만들어 둔 하부장의 설정을 불러올 때: 뒤쪽 사용이 적혀 있지 않으면 없음
          Sketchup.write_default(DICT, 'lower_rear', 'none'); Sketchup.write_default(DICT, 'lower_cz', 'none')
        end
        if !Lower.isl? && (rm = v['rmods'] || (v['rear'].is_a?(Hash) ? v['rear']['rm'] : nil)).is_a?(Array)
          Sketchup.write_default(DICT, 'lower_rmods', Lower.rear_list(rm).map { |m| { 't' => m[:t], 'w' => m[:w].round(1), 'n' => m[:n], 'dn' => m[:dn] } }.to_json.tr('"', "'"))
        end
        unless Lower.isl?
          Sketchup.write_default(DICT, 'lower_nokick', [true, 1, '1'].include?(v['nk']) ? 1 : 0) if v.key?('nk')
          Sketchup.write_default(DICT, 'lower_nochan', [true, 1, '1'].include?(v['nc']) ? 1 : 0) if v.key?('nc')
        end
        k = v['kick_h'].to_f; t = v['top_t'].to_f
        Sketchup.write_default(DICT, Lower.pk('lower_kick_h2'), k) if k >= 50.0 && k <= 250.0
        Sketchup.write_default(DICT, Lower.pk('lower_top_t'), t) if t >= 5.0 && t <= 60.0
        Sketchup.write_default(DICT, Lower.pk('lower_ep_l'), v['ep_l'].to_i == 1 ? 1 : 0)
        Sketchup.write_default(DICT, Lower.pk('lower_ep_r'), v['ep_r'].to_i == 1 ? 1 : 0)
        Sketchup.write_default(DICT, Lower.pk('lower_back'), v['back'].to_i == 1 ? 1 : 0)
        rbv = v['robo'].to_s
        Sketchup.write_default(DICT, Lower.pk('lower_robo'), rbv) if rbv == 'none' || (defined?(::DabinAppliance::Robo) && ::DabinAppliance::Robo::LIST.any? { |f| f[:id] == rbv })
        fc = v['faucet'].to_s
        Sketchup.write_default(DICT, Lower.pk('lower_faucet'), fc) if fc == 'none' || Lower.faucets.include?(fc)
        sk = v['sink'].to_s
        Sketchup.write_default(DICT, Lower.pk('lower_sink'), sk) if sk == 'none' || Lower.sink_list.any? { |q| q[:id] == sk }
        if defined?(::DabinAppliance::Dish) && ::DabinAppliance::Dish::LIST.any? { |f| f[:id] == v['dish'].to_s }
          Sketchup.write_default('DabinAppliance', 'dish_fam', v['dish'].to_s)
        end
      end

      def self.show(tool)
        @tool = tool
        if @dlg && @dlg.visible? && @bound == 2 && DabinFurniture::Hub.owner == key          # (창에 다른 탭·기다리는 화면이 떠 있으면 내용을 새로 넣는다) 이미 떠 있으면 그 창에 새 내용만 보낸다 (닫았다 다시 띄우면 깜빡인다). 예전 방식으로 띄운 창이면 새로 띄운다
          push(tool)
          return
        end
        close
        @dlg = DabinFurniture::Hub.dialog(dialog_title: '가구 - 하부장', preferences_key: key,
                                  width: 720, height: (Lower.isl? ? 900 : 770), resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('change') do |_ctx, json|
          begin
            store(json)
            @tool.changed if @tool
          rescue StandardError => e
            DabinFurniture.log("#{Lower.label} 설정 바꾸기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
          end
        end
        dlg.add_action_callback('tab') { |_ctx, t| DabinFurniture::Hub.switch(t) }
        dlg.add_action_callback('space') { |_ctx| DabinFurniture::Hub.space }      # 설정창에서 스페이스를 눌러도 선택 도구로 간다
        dlg.add_action_callback('apply') { |_ctx| @tool.commit if @tool }
        dlg.add_action_callback('cancel') { |_ctx| @tool.cancel if @tool }
        dlg.add_action_callback('flip') { |_ctx| @tool.flip if @tool && @tool.respond_to?(:flip) }
        @bound = 2
        dlg.set_html(html(tool))
        dlg.set_on_closed { @tool.closed if @tool }
        DabinFurniture::Hub.present(dlg)
      end
    end
  end
end

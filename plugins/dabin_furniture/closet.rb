# frozen_string_literal: true
# 다빈 가구 - 붙박이장 탭
#   박스 앞면을 클릭하면 가로를 통(한 통 최대 1000)으로 나누고, 통마다 안쪽 구성을 따로 정한다:
#   상단 칸 · 옷봉(없음/1단/2단) · 선반 수 · 속서랍 수.
#   통 안은 다시 나눌 수 있다: 안 나눔 / 아래만 좌우로 나눔(위는 통짜) / 세로로 길게 좌우로 나눔. 나눈 칸마다 옷봉·선반·속서랍을 따로 정한다.
#   손잡이: 젤라 7717 히든 사각 라운드 플랩손잡이 화이트 140 (문 옆날에 붙는 흰 판) / 일체형 알루미늄 손잡이(문 높이 전체)
#   부재 = [이름, 종류, x0, x1, d0, d1, z0, z1] (mm, x 왼→오, d 벽→앞, z 위로) - 다른 탭과 같은 규칙

require 'json'

module DabinFurniture
  module Closet
    MM = 1.0 / 25.4 unless defined?(MM)
    DICT = 'DabinFurniture' unless defined?(DICT)
    T = 18.0; DT = 18.0; BUMP = 2.0; BACK = 9.0; GAP = 4.0; ET = 18.0      # GAP = 문 사이 틈 · EP 와의 틈
    PL = 60.0          # 좌대 높이
    PL_IN = 20.0       # 좌대가 문 앞선에서 들어간 깊이
    PL_SHOW = 20.0     # 문 밑으로 보이는 좌대 높이 (문은 바닥에서 20 떠서 시작)
    MH = 60.0          # 상단 몰딩 높이
    MOULDS = { 'none' => '무몰딩', 'in' => '속몰딩', 'surround' => '서라운딩' }.freeze
    DOOR_TAG = '다빈 붙박이장 문'
    TOP_H = 400.0      # 상단 칸 높이
    DR_H = 200.0       # 속서랍 한 단 앞판 높이
    XD_H = 295.0       # 노출 서랍(문 밑에 밖으로 보이는 서랍) 한 단 앞판 높이 (3단이면 문 아랫선 914)
    DR_IN = 40.0       # 속서랍 앞판이 통 앞에서 들어간 깊이 (문·경첩에 안 걸리게)
    DR_BACK = 80.0     # 붙박이장 속서랍 · 목대가 통 앞에서 들어간 깊이 (경첩 팔이 앞끝에서 71 까지 들어와서 그 뒤로 물린다)
    SP = 22.0          # 속서랍 양옆 목대 (경첩을 피하는 덧판)
    HANG = 1000.0      # 옷봉 아래로 비워 두는 옷 길이
    # 손잡이 3가지: 플랩 손잡이 2종 (문 옆날에 붙는 흰색) + 일체형 알루미늄 (두 짝이면 오른쪽 문에만)
    #   len = 길이, rr = 휘는 반지름, sweep = 휘는 각도(도), tail = 끝 곧은 길이, cr = 끝 모서리 반지름
    HANDLES = { 'ikea' => '이케아 빌스브로 120', 'f7717' => '젤라 7717 140', 'none' => '손잡이 없음' }.freeze     # 손잡이는 이 두 가지만 (긴 손잡이·알루미늄 손잡이는 뺐다)
    HALVES = { 'none' => '없음', 'l' => '왼쪽 끝', 'r' => '오른쪽 끝' }.freeze
    SHAPES = {
      'ikea' => { name: '이케아 빌스브로 120 화이트 (703.343.02)', len: 120.0, rr: 15.0, sweep: 90.0, tail: 3.0, cr: 12.0, mat: '다빈_가구_이케아 빌스브로 (화이트)' },
      'f7717' => { name: '젤라 7717 히든 사각 라운드 플랩손잡이 화이트 140', len: 140.0, rr: 17.0, sweep: 120.0, tail: 4.0, cr: 10.0, mat: '다빈_가구_젤라 7717 (화이트)' },
      'long' => { name: '모데나 롱 가구손잡이 화이트 1000', len: 1000.0 }       # 이것만 모양이 달라 calc 에서 따로 만든다 (문 앞면에 붙는 긴 막대)
    }.freeze
    DEF_MOD = { 'top' => 1, 'rod' => 1, 'sh' => 1, 'dr' => 2, 'xd' => 0 }.freeze

    # 나눈 칸 하나의 구성 (옷봉 · 선반 수 · 속서랍 수)
    def self.cfix(c, d)
      c = {} unless c.is_a?(Hash)
      { 'rod' => [[(c['rod'] || d['rod']).to_i, 0].max, 1].min, 'sh' => [[(c['sh'] || d['sh']).to_i, 0].max, 8].min, 'dr' => [[(c['dr'] || d['dr']).to_i, 0].max, 5].min }
    end

    # 통 하나의 구성. split: 0 = 안 나눔 / 1 = 아래만 좌우로 나눔(위는 통짜) / 2 = 세로로 길게 좌우로 나눔
    #   안 나눈 칸·왼쪽 칸 = 통 자체의 rod·sh·dr / 오른쪽 칸 = b / (아래만 나눌 때) 위 칸 = u / low = 아래 칸 높이
    def self.fix(m)
      m = {} unless m.is_a?(Hash)
      { 'top' => m['top'].to_i.zero? && m.key?('top') ? 0 : 1, 'rod' => [[(m['rod'] || 1).to_i, 0].max, 2].min,
        'sh' => [[(m['sh'] || 1).to_i, 0].max, 8].min, 'dr' => [[(m['dr'] || 2).to_i, 0].max, 5].min, 'xd' => [[(m['xd'] || 0).to_i, 0].max, 4].min,
        'van' => [[m['van'].to_i, 0].max, 2].min, 'vin' => m['vin'].to_i == 1 ? 1 : 0,
        # 화장대 세부: vh 상판 높이(0 = 기본: 서랍형 800 · 의자형 750) · vn 서랍 단 수 · vm 거울 문 수(0 = 자동) · vg 상판~거울 문 띄움 · th 상단 칸 높이
        'vh' => (m['vh'].to_f.zero? ? 0.0 : [[m['vh'].to_f, 650.0].max, 950.0].min), 'vn' => [[(m['vn'] || 3).to_i, 2].max, 4].min, 'vm' => [[m['vm'].to_i, 0].max, 3].min,
        'vg' => [[(m['vg'] || 200).to_f, 100.0].max, 400.0].min, 'th' => [[(m['th'] || TOP_H).to_f, 250.0].max, 700.0].min,       # 화장대: 0 없음 / 1 서랍형 / 2 의자형 · vin 1 = 문 안에 넣기(매립)
        'split' => [[m['split'].to_i, 0].max, 2].min, 'low' => [[(m['low'] || 900).to_f, 400.0].max, 1600.0].min,
        'b' => cfix(m['b'], { 'rod' => 0, 'sh' => 3, 'dr' => 0 }), 'u' => cfix(m['u'], { 'rod' => 1, 'sh' => 0, 'dr' => 0 }) }
    end

    # scope 'vanity' = 화장대 탭 (붙박이장과 같은 계산을 통 하나짜리로 쓴다. 설정은 따로 저장)
    def self.opts(scope = 'closet')
      if scope == 'vanity'
        vm = begin
          JSON.parse(Sketchup.read_default(DICT, 'vanity_mod', '{}').to_s.tr("'", '"'))
        rescue StandardError
          {}
        end
        vm = {} unless vm.is_a?(Hash)
        vm = fix(vm)
        vm['van'] = 1 if vm['van'].zero?
        hd = Sketchup.read_default(DICT, 'closet_handle', 'ikea').to_s
        ml = Sketchup.read_default(DICT, 'vanity_mould', 'in').to_s
        return { half: 'none', n: 1, mods: [vm], handle: HANDLES.key?(hd) ? hd : 'ikea', mould: MOULDS.key?(ml) ? ml : 'in',
                 ep_l: Sketchup.read_default(DICT, 'vanity_ep_l', '0').to_s == '1', ep_r: Sketchup.read_default(DICT, 'vanity_ep_r', '0').to_s == '1' }
      end
      if scope == 'shoe'
        raw = begin
          JSON.parse(Sketchup.read_default(DICT, 'shoe_mods', '[]').to_s.tr("'", '"'))
        rescue StandardError
          []
        end
        raw = [] unless raw.is_a?(Array)
        hd = Sketchup.read_default(DICT, 'closet_handle', 'ikea').to_s
        ml = Sketchup.read_default(DICT, 'shoe_mould', 'in').to_s
        hv = Sketchup.read_default(DICT, 'shoe_half', 'none').to_s
        on = lambda { |k| Sketchup.read_default(DICT, k, 0).to_i == 1 }
        return { shoe: true, empty: on.call('shoe_empty'), hpos: Sketchup.read_default(DICT, 'shoe_hpos', -1).to_i, half: HALVES.key?(hv) ? hv : 'none',
                 n: [Sketchup.read_default(DICT, 'shoe_n', 0).to_i, 0].max, mods: raw.map { |m| shoe_fix(m) }, handle: HANDLES.key?(hd) ? hd : 'ikea', mould: MOULDS.key?(ml) ? ml : 'in',
                 ep_l: Sketchup.read_default(DICT, 'shoe_ep_l', '0').to_s == '1', ep_r: Sketchup.read_default(DICT, 'shoe_ep_r', '0').to_s == '1',
                 sn: [Sketchup.read_default(DICT, 'shoe_sn', 0).to_i, 0].max, ch: on.call('shoe_ch'), float: on.call('shoe_float'), fh: Sketchup.read_default(DICT, 'shoe_fh', SH_FL).to_f, lf: on.call('shoe_lf'), lo: on.call('shoe_lo'),
                 oz: Sketchup.read_default(DICT, 'shoe_oz', SH_OZ).to_f, oh: Sketchup.read_default(DICT, 'shoe_oh', SH_OH).to_f }
      end
      raw = begin
        JSON.parse(Sketchup.read_default(DICT, 'closet_mods', '[]').to_s.tr("'", '"'))
      rescue StandardError
        []
      end
      raw = [] unless raw.is_a?(Array)
      hd = Sketchup.read_default(DICT, 'closet_handle', 'ikea').to_s
      ml = Sketchup.read_default(DICT, 'closet_mould', 'in').to_s
      hv = Sketchup.read_default(DICT, 'closet_half', 'none').to_s
      { empty: Sketchup.read_default(DICT, 'closet_empty', 0).to_i == 1, hpos: Sketchup.read_default(DICT, 'closet_hpos', -1).to_i, half: HALVES.key?(hv) ? hv : 'none', n: [Sketchup.read_default(DICT, 'closet_n', 0).to_i, 0].max, mods: raw.map { |m| fix(m) }, handle: HANDLES.key?(hd) ? hd : 'ikea', mould: MOULDS.key?(ml) ? ml : 'in',
        ep_l: Sketchup.read_default(DICT, 'closet_ep_l', '0').to_s == '1', ep_r: Sketchup.read_default(DICT, 'closet_ep_r', '0').to_s == '1' }
    end

    # 새로 시작: 통이 하나도 없는 빈 상태로 돌린다 (가구 버튼을 다시 누르거나, 하나를 만들고 난 뒤). 손잡이·몰딩·EP 는 그대로 둔다
    # 지금 설정을 (한 번도 안 건드려 저장된 적 없는 것까지) 모두 저장한다
    def self.persist(scope)
      o = opts(scope)
      wr = lambda { |k, v| Sketchup.write_default(DICT, k, v) }
      wr.call('closet_handle', o[:handle].to_s)
      wr.call('ep_side', DabinFurniture.ep_back? ? 'back' : 'front') if DabinFurniture.respond_to?(:ep_back?)
      if scope == 'vanity'
        wr.call('vanity_mod', o[:mods][0].to_json.gsub('"', "'")); wr.call('vanity_mould', o[:mould].to_s)
        wr.call('vanity_ep_l', o[:ep_l] ? '1' : '0'); wr.call('vanity_ep_r', o[:ep_r] ? '1' : '0')
        return
      end
      pk = Closet.pk(scope)
      wr.call("#{pk}_mods", o[:mods].to_json.gsub('"', "'")); wr.call("#{pk}_mould", o[:mould].to_s); wr.call("#{pk}_half", o[:half].to_s)
      wr.call("#{pk}_hpos", o[:hpos].to_i); wr.call("#{pk}_n", o[:n].to_i)
      wr.call("#{pk}_ep_l", o[:ep_l] ? '1' : '0'); wr.call("#{pk}_ep_r", o[:ep_r] ? '1' : '0')
      return unless scope == 'shoe'
      %i[float lf lo ch].each { |k| wr.call("shoe_#{k}", o[k] ? 1 : 0) }
      %i[fh oz oh].each { |k| wr.call("shoe_#{k}", o[k].to_f) }
      wr.call('shoe_sn', o[:sn].to_i)
    rescue StandardError => e
      DabinFurniture.log("설정 저장 오류: #{e.class}: #{e.message}")
    end

    # 파일을 읽을 때 한 번: 예전 방식(만든 뒤 빈 화면)으로 비워져 있던 것을 푼다
    begin
      %w[closet shoe].each { |k| Sketchup.write_default(DICT, "#{k}_empty", 0) if Sketchup.read_default(DICT, "#{k}_empty", 0).to_i == 1 }
    rescue StandardError
      nil
    end

    def self.pk(scope); scope.to_s == 'shoe' ? 'shoe' : 'closet'; end      # 설정 이름 앞머리 (신발장은 따로 저장한다)

    # 가구 버튼(도구모음)을 눌렀을 때 불린다: 가구 창이 이미 떠 있으면 그 창을 그대로 쓴다 (내용을 비우지 않는다).
    # 창이 없을 때만 붙박이장·신발장을 빈 화면에서 새로 시작한다
    def self.reset!
      # (빈 화면으로 비우지 않는다 — 만든 뒤에도, 가구 버튼을 눌러도 마지막 구성이 그대로 보인다. 통을 Delete 로 다 뺐을 때만 빈 화면)
      %w[closet shoe].each { |pk| Sketchup.write_default(DICT, "#{pk}_empty", 0) if Sketchup.read_default(DICT, "#{pk}_empty", 0).to_i == 1 && Sketchup.read_default(DICT, "#{pk}_mods", '[]').to_s == '[]' }
    end

    def self.clear!(scope = 'closet')
      pk = Closet.pk(scope)
      Sketchup.write_default(DICT, "#{pk}_empty", 1)
      Sketchup.write_default(DICT, "#{pk}_mods", '[]')
      Sketchup.write_default(DICT, "#{pk}_half", 'none')
      Sketchup.write_default(DICT, "#{pk}_hpos", -1)
      Sketchup.write_default(DICT, "#{pk}_n", 0)
      Sketchup.write_default(DICT, "#{pk}_manual", 0)
    end

    # 통 수: 자동 = 한 통이 1000 을 넘지 않게, ← → 로 바꾸면 그 수로
    def self.count(o, span)
      hf = o[:half].to_s == 'l' || o[:half].to_s == 'r' ? 0.5 : 0.0       # 반통이 있으면 그만큼을 빼고 센다
      n = o[:n].to_i
      n = [(span / 1000.0 - hf).ceil, 1].max if n < 1
      # 한 통이 400 보다 좁아지지 않게 한다 (전에는 300 까지 허용해서, 통 추가를 계속 누르거나 넓은 박스에서 정해 둔 통 수가 남아 있으면
      # 좁은 박스가 문 한 짝짜리 300 통 여러 개로 잘게 나뉘었다)
      [[n, 1].max, [(span / 400.0 - hf).floor, 1].max].min
    end

    # ------------------------------------------------------------------
    # 신발장: 붙박이장과 같은 틀(통 · 반통 · 몰딩 · EP)에 신발장용 안쪽 구성을 넣는다
    #   통마다: op 오픈장(가운데 열린 칸 — 옆 통도 켜면 한 칸으로 이어진다) · dw 중간 서랍(밑을 잡아 여는 서랍) · um 우산칸 · ss 선반 수(0 = 자동)
    #   전체: float 하부 띄움 · fh 띄움 높이 · lf 하부 간접등 · lo 오픈장 간접등 · oz 오픈장 바닥 높이 · oh 오픈장 높이
    # ------------------------------------------------------------------
    SH_OZ = 900.0; SH_OH = 350.0; SH_DW = 160.0; SH_FL = 150.0; SH_GRIP = 20.0; UM_W = 180.0; SH_CH = 30.0; SH_CR = 25.0

    SH_FIL = 18.0      # 코너 휠라 (ㄱ자로 만나는 자리에서 문끼리 안 부딪히게 띄우는 막음판 — 상부장과 같다)

    # ㄱ자·ㄷ자 코너 찾기 (상부장과 같은 방식): 이 박스의 왼쪽·오른쪽 끝에 직각으로 만나는 옆 신발장(또는 ㄱ자 박스에서 나눠 둔 아직 안 만든 다리)이 있는가.
    #   { t: :blind, bw: } = 내 통이 벽까지 가고, 옆 장이 내 앞을 bw 만큼 가린다 (멍장)  /  { t: :butt, x: } = 내 통이 옆 장 앞에 바로 붙는다
    def self.sense_corner(model, plan, h, dd, skip = [], skip_uid = nil)
      res = { l: nil, r: nil }
      w = plan[:w]
      at = lambda { |p| v = p - plan[:origin]; [(v % plan[:right]) / MM, (v % plan[:out]) / MM, v.z.to_f / MM] }
      et = DabinFurniture.et
      cands = []                                   # [만든 신발장인가, 변환, 크기, 묶음] — 맨 위의 신발장·박스 + 신발장 세트 안의 다리들
      model.active_entities.grep(Sketchup::Group).each do |g|
        next unless g.valid?
        if g.get_attribute(DICT, 'kind') == SSET   # 세트: 고치는 다리(skip_uid)만 빼고 나머지 다리는 옆 장으로 본다
          shoe_legs_of(g).each { |lg| cands << [true, et * g.transformation * Geom::Transformation.new(lg['t']), lg['dim'], g] unless skip_uid && lg['uid'] == skip_uid }
          next
        end
        next if skip.include?(g)
        made = g.get_attribute(DICT, 'tab').to_s == 'shoe'
        next unless made || (g.get_attribute(DICT, 'leg') && g.get_attribute(DICT, 'kind').nil?)
        cands << [made, et * g.transformation, g.get_attribute(DICT, 'dim'), g]
      end
      cands.each do |made, tw, dim, g|
        next if (tw.xaxis.normalize % plan[:right]).abs > 0.2 || tw.zaxis.normalize.z < 0.9      # 직각으로 만나는 것만
        pts = if made && dim.is_a?(Array) && dim.size == 3
                [0.0, dim[0].to_f].flat_map { |x| [0.0, -dim[2].to_f].flat_map { |y| [0.0, dim[1].to_f].map { |z| Geom::Point3d.new(x * MM, y * MM, z * MM).transform(tw) } } }
              else
                bb = g.definition.bounds; (0..7).map { |i| bb.corner(i).transform(tw) }
              end
        q = pts.map { |p| at.call(p) }
        xs = q.map { |v| v[0] }.minmax; ds = q.map { |v| v[1] }.minmax; zs = q.map { |v| v[2] }.minmax
        next if [zs[1], h].min - [zs[0], 0.0].max < 100.0
        [[:l, xs[0], xs[1]], [:r, w - xs[1], w - xs[0]]].each do |side, a, b|
          c = nil
          if ds[0] >= dd - 60.0 && ds[0] <= dd + 100.0 && a >= -400.0 && a <= 600.0 && b >= 150.0 && b - a >= 150.0 && b - a <= 900.0 && b < w - 250.0
            c = { t: :blind, bw: b.round(1) }
          elsif ds[0] <= 60.0 && ds[1] >= dd - 60.0 && b >= -100.0 && b <= 900.0 && b - a >= 150.0 && b < w - 250.0
            c = { t: :butt, x: [b, 0.0].max.round(1) }
          end
          res[side] ||= c if c
          # (모서리만 맞닿는 ㄱ자·ㄷ자의 빈 구석은 세트로 합칠 때 '코너 막음'으로 한꺼번에 채운다 → fill_nooks. 만드는 순서와 상관없이 모든 구석이 막힌다)
        end
      end
      DabinFurniture.log("신발장 코너 찾기: 왼쪽 #{res[:l].inspect} · 오른쪽 #{res[:r].inspect} · 구석 #{res[:dl].inspect} #{res[:dr].inspect}")
      res
    rescue StandardError => er
      DabinFurniture.log("신발장 코너 찾기 오류: #{er.class}: #{er.message}")
      { l: nil, r: nil }
    end

    # ── 신발장 세트 (하부장 세트와 같은 방식) ──
    #   ㄱ자·ㄷ자로 만나는 신발장들을 한 덩어리 묶음으로 합친다. 안에는 부재가 바로 들어 있고(다리별 묶음 없음), 부재마다 어느 다리 것인지 적어 둔다.
    #   다리마다의 크기·설정·자리는 세트에 적어 둔다 → 고칠 때는 그 기록대로 다리별 신발장으로 풀었다가(unwrap) 끝나면 다시 합친다(wrap).
    SSET = 'shoeset'
    SET_TABS = %w[shoe upper closet tall vanity].freeze
    SET_TITLE = { 'shoe' => '신발장', 'upper' => '상부장', 'closet' => '붙박이장', 'tall' => '키큰장', 'vanity' => '화장대' }.freeze

    # 이 묶음이 가구 세트(ㄱ자·ㄴ자·ㄷ자로 이어진 가구를 한 덩어리로 합친 것)면 그 가구 종류('shoe'·'upper'…), 아니면 nil. (하부장 세트는 하부장 쪽에서 따로 다룬다)
    def self.set_tab(g)
      m = g.get_attribute(DICT, 'kind').to_s.match(/\A([a-z]+)set\z/)
      m && SET_TABS.include?(m[1]) ? m[1] : nil
    end

    def self.shoe_legs_of(set)
      v = JSON.parse(set.get_attribute(DICT, 'legs').to_s)
      v.is_a?(Array) ? v.select { |q| q.is_a?(Hash) && q['dim'].is_a?(Array) && q['dim'].size == 3 && q['t'].is_a?(Array) && q['t'].size == 16 } : []
    rescue StandardError
      []
    end

    # 세트 안에서 그 점이 놓인(가장 가까운) 다리를 '고칠 신발장'으로 읽는다
    def self.read_set_leg(set, pt)
      tab = set_tab(set) || 'shoe'
      host = DabinFurniture.et * set.transformation
      best = nil; bd = nil
      shoe_legs_of(set).each do |lg|
        tw = host * Geom::Transformation.new(lg['t'])
        q = pt.transform(tw.inverse)
        x = q.x.to_f / MM; y = -q.y.to_f / MM
        w, h, d = lg['dim'].map(&:to_f)
        at0 = lg['attrs'].is_a?(Hash) ? lg['attrs'] : {}
        pf = begin
          JSON.parse((lg['prefs'] || at0['prefs']).to_s)
        rescue StandardError
          nil
        end
        next unless pf.is_a?(Hash)
        right = Geom::Vector3d.new(tw.xaxis.x, tw.xaxis.y, 0); out = Geom::Vector3d.new(-tw.yaxis.x, -tw.yaxis.y, 0)
        next if right.length.to_f < 1.0e-9 || out.length.to_f < 1.0e-9
        right.normalize!; out.normalize!
        st = begin
          JSON.parse((lg['steps'] || at0['steps']).to_s)
        rescue StandardError
          nil
        end
        dist = [[-x, x - w, 0.0].max, [-y, y - d, 0.0].max].max      # 그 다리 자리에서 벗어난 거리 (안이면 0)
        next unless bd.nil? || dist < bd
        bd = dist
        best = { ents: [set], plan: { origin: tw.origin, right: right, out: out, w: w }, h: h, d: d, edit: true, tab: tab, prefs: pf, steps: st, sset: true, uid: lg['uid'] }
      end
      best
    rescue StandardError => er
      DabinFurniture.log("신발장 세트 다리 읽기 오류: #{er.class}: #{er.message}")
      nil
    end

    # 새로 만들거나 고칠 자리 근처의 신발장 세트들 (+ 지금 고치는 세트)
    def self.sets_near(model, plan, h, dd, own = [], tab = 'shoe')
      et = DabinFurniture.et
      near = Geom::BoundingBox.new
      [[-150.0, -150.0], [plan[:w] + 150.0, -150.0], [plan[:w] + 150.0, dd + 150.0], [-150.0, dd + 150.0]].each do |x, d|
        [-50.0, h + 50.0].each { |z| q = plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], d * MM); near.add(et.inverse * Geom::Point3d.new(q.x, q.y, q.z + z * MM)) }
      end
      model.active_entities.grep(Sketchup::Group).select { |g| g.valid? && g.get_attribute(DICT, 'kind') == "#{tab}set" && (own.include?(g) || !g.bounds.intersect(near).empty?) }
    end

    # 세트 풀기: 부재들을 다리별 신발장 묶음으로 다시 나눈다 (다시 짓지 않고 그대로 나누기만 한다). { 다리 표 => 그 다리 묶음 }
    def self.unwrap_set(model, set)
      legs = shoe_legs_of(set)
      return {} if legs.empty?
      ae = model.active_entities
      base = set.transformation; m = set.material; ly = set.layer
      set.material = nil                           # (풀 때 세트 색이 부재마다 박히지 않게)
      items = (set.explode || []).select { |x| x.is_a?(Sketchup::Drawingelement) && x.valid? }
      nk = items.select { |x| x.get_attribute(DICT, 'nook') }      # 코너 막음은 다리 것이 아니다: 지웠다가 다시 합칠 때 새로 만든다
      items -= nk
      ae.erase_entities(nk) unless nk.empty?
      out = {}
      legs.each do |lg|
        ps = items.select { |x| x.valid? && x.get_attribute(DICT, 'lg') == lg['uid'] }
        next if ps.empty?
        g = ae.add_group(ps)
        t = base * Geom::Transformation.new(lg['t'])
        g.entities.transform_entities(t.inverse * g.transformation, g.entities.to_a)      # 부재는 제자리에 두고 묶음의 기준(원점·방향)만 그 다리의 것으로
        g.transformation = t
        g.name = lg['name'].to_s
        g.material = m if m && m.valid?
        g.layer = ly
        if lg['attrs'].is_a?(Hash)                 # 그 다리 묶음에 적혀 있던 것을 그대로 되돌린다
          lg['attrs'].each { |k, v| g.set_attribute(DICT, k, v) }
        else
          g.set_attribute(DICT, 'kind', 'closet'); g.set_attribute(DICT, 'tab', 'shoe')
          g.set_attribute(DICT, 'dim', lg['dim'].map(&:to_f)); g.set_attribute(DICT, 'prefs', lg['prefs'].to_s)
          g.set_attribute(DICT, 'steps', lg['steps'].to_s) unless lg['steps'].to_s.empty?
        end
        g.set_attribute(DICT, 'uid', lg['uid'])
        out[lg['uid']] = g
      end
      out
    end

    # 만들기 직전에: 새로 만들거나 고칠 자리 근처의 세트를 푼다. 세트 안의 다리를 고치는 중이면 박스가 가리키는 것을 그 다리 묶음으로 바꿔 돌려준다
    def self.open_sets(model, box, tab)
      sets_near(model, box[:plan], box[:h], box[:d], box[:ents], tab).each do |st|
        mine = box[:sset] && box[:ents].include?(st)
        mp = unwrap_set(model, st)
        next unless mine
        raise '세트에서 고칠 가구를 찾지 못했습니다.' unless mp[box[:uid]]
        box = box.merge(ents: [mp[box[:uid]]])
      end
      box
    end

    # 세트 싸기: 직각으로 맞닿은(ㄱ자·ㄴ자·ㄷ자) 같은 종류의 가구들을 한 덩어리 묶음으로 합친다. 따로 떨어진 가구는 그대로 둔다
    def self.wrap_legs(model, tab = 'shoe')
      ae = model.active_entities
      et = DabinFurniture.et
      cabs = ae.grep(Sketchup::Group).select do |g|
        dm = g.valid? ? g.get_attribute(DICT, 'dim') : nil
        dm.is_a?(Array) && dm.size == 3 && g.get_attribute(DICT, 'tab').to_s == tab && !g.get_attribute(DICT, 'kind').to_s.empty? && set_tab(g).nil?
      end
      return if cabs.size < 2
      info = cabs.map { |g| [g, et * g.transformation, g.get_attribute(DICT, 'dim').map(&:to_f)] }
      link = Hash.new { |hh, k| hh[k] = [] }
      info.each do |g, tw, dim|
        inv = tw.inverse
        info.each do |g2, tw2, dim2|
          next if g2.equal?(g)
          next if (tw2.xaxis.normalize % tw.xaxis.normalize).abs > 0.2 || tw2.zaxis.normalize.z < 0.9 || tw.zaxis.normalize.z < 0.9      # 직각으로 만나는 것만
          q = [0.0, dim2[0]].flat_map { |x| [0.0, -dim2[2]].flat_map { |y| [0.0, dim2[1]].map { |z| Geom::Point3d.new(x * MM, y * MM, z * MM).transform(tw2).transform(inv) } } }
          xs = q.map { |p| p.x.to_f / MM }.minmax; ds = q.map { |p| -p.y.to_f / MM }.minmax; zs = q.map { |p| p.z.to_f / MM }.minmax
          next if [xs[0] - dim[0], -xs[1], 0.0].max > 60.0 || [ds[0] - dim[2], -ds[1], 0.0].max > 60.0      # 위에서 본 자리가 맞닿아(60 안) 있어야 한다
          next if [zs[1], dim[1]].min - [zs[0], 0.0].max < 100.0
          link[g] << g2; link[g2] << g
        end
      end
      seen = []
      cabs.each do |g|
        next if seen.include?(g) || link[g].empty?
        grp = [g]; i = 0
        while i < grp.size
          link[grp[i]].each { |nb| grp << nb unless grp.include?(nb) }
          i += 1
        end
        seen.concat(grp)
        mat0 = grp.map(&:material).compact.find(&:valid?)
        set = ae.add_group(grp)
        kids = set.entities.grep(Sketchup::Group).select { |c| c.get_attribute(DICT, 'tab').to_s == tab && c.get_attribute(DICT, 'dim').is_a?(Array) }
        legs = kids.map do |c|
          uid = c.get_attribute(DICT, 'uid').to_s
          uid = "#{Time.now.to_f}-#{rand(1_000_000)}" if uid.empty?
          c.entities.to_a.each { |p| p.set_attribute(DICT, 'lg', uid) }      # 부재마다 어느 다리 것인지 적어 둔다 (풀 때 그대로 나눈다)
          attrs = {}
          (ad = c.attribute_dictionary(DICT)) && ad.each_pair { |k, v| attrs[k] = v }      # 그 다리에 적혀 있는 것 전부 (풀 때 그대로 되돌린다)
          { 'dim' => c.get_attribute(DICT, 'dim'), 'attrs' => attrs, 'uid' => uid, 'name' => c.name.to_s, 't' => c.transformation.to_a }
        end
        kids.each { |c| c.material = nil; c.explode }      # 다리별 묶음은 남기지 않는다 (색은 세트에 한 번만)
        set.material = mat0 if mat0
        set.name = "#{SET_TITLE[tab]} 세트 #{legs.map { |q| q['dim'][0].to_f.round }.join(' + ')}"
        set.set_attribute(DICT, 'kind', "#{tab}set")
        set.set_attribute(DICT, 'legs', legs.to_json)
        set.layer = model.layers[DabinFurniture::TAG] || model.layers.add(DabinFurniture::TAG)
        fill_nooks(set, legs, tab.to_s == 'upper' ? 20.0 : 0.0)      # 상부장: 문이 통 밑으로 20 내려오므로, 코너 막음은 통 밑면 높이에서 시작한다 (문 높이까지 내려오지 않게)
      end
    end

    # 코너 막음: ㄱ자·ㄷ자에서 두 다리가 모서리만 맞닿아 생기는 빈 구석(한 다리의 끝 옆 × 다른 다리의 끝 옆)을 꽉 찬 덩어리로 채운다.
    #   위에서 봐도 옆에서 봐도 뚫려 보이지 않는다. 색 없이 만들어 세트를 칠하면 같이 칠해진다. 만드는 순서·방향과 상관없이 세트의 모든 구석에 적용
    def self.fill_nooks(set, legs, lift = 0.0)
      recs = legs.map do |lg|
        t = Geom::Transformation.new(lg['t'])
        ux = Geom::Vector3d.new(t.xaxis.x, t.xaxis.y, 0); uo = Geom::Vector3d.new(-t.yaxis.x, -t.yaxis.y, 0)
        next nil if ux.length.to_f < 1.0e-9 || uo.length.to_f < 1.0e-9
        ux.normalize!; uo.normalize!
        w, h, d = lg['dim'].map(&:to_f)
        { o: t.origin, ux: ux, uo: uo, w: w, h: h, d: d }
      end.compact
      pt = lambda { |r, x, dd| r[:o].offset(r[:ux], x * MM).offset(r[:uo], dd * MM) }
      # 다리 r 의 끝(e = 0 왼쪽 / 1 오른쪽) 옆으로 폭 g 만큼의 자리 [네 모서리, 가운데]
      spot = lambda do |r, e, g|
        xa, xb = e.zero? ? [-g, 0.0] : [r[:w], r[:w] + g]
        [[pt.call(r, xa, 0.0), pt.call(r, xb, 0.0), pt.call(r, xb, r[:d]), pt.call(r, xa, r[:d])], pt.call(r, (xa + xb) / 2.0, r[:d] / 2.0)]
      end
      inside = lambda do |r, q|
        v = q - r[:o]
        x = (v % r[:ux]) / MM; dd = (v % r[:uo]) / MM
        x > 5.0 && x < r[:w] - 5.0 && dd > 5.0 && dd < r[:d] - 5.0
      end
      done = []
      recs.each do |p|
        recs.each do |q|
          next if q.equal?(p) || (p[:ux] % q[:ux]).abs > 0.2
          [0, 1].each do |e|
            cs, c = spot.call(p, e, q[:d])
            next unless [0, 1].any? { |e2| _c2, cc = spot.call(q, e2, p[:d]); Math.hypot(cc.x - c.x, cc.y - c.y) < 15.0 * MM }
            next if recs.any? { |r| inside.call(r, c) }
            next if done.any? { |k| Math.hypot(k.x - c.x, k.y - c.y) < 15.0 * MM }
            done << c
            z0 = [p[:o].z, q[:o].z].min + lift * MM
            z1 = [p[:o].z + p[:h] * MM, q[:o].z + q[:h] * MM].min
            next unless z1 - z0 > 50.0 * MM
            # 전에 만든 다리에는 그 구석을 덮는 윗면 판이 이미 달려 있을 수 있다: 그 판과 같은 자리에 또 겹쳐 만들지 않게, 판 아래까지만 채운다
            tp = Geom::Point3d.new(c.x, c.y, z1 - 9.0 * MM)
            z1 -= T * MM if set.entities.grep(Sketchup::Group).any? { |k| !k.get_attribute(DICT, 'nook') && k.bounds.contains?(tp) }
            g = set.entities.add_group
            f = g.entities.add_face(cs.map { |k| Geom::Point3d.new(k.x, k.y, z0) })
            f.reverse! if f.normal.z < 0
            f.pushpull(z1 - z0)
            g.name = '코너 막음'
            g.set_attribute(DICT, 'nook', true)
            g.set_attribute(DICT, 'paint', true)
          end
        end
      end
      DabinFurniture.log("코너 막음: #{done.size}곳") unless done.empty?
    rescue StandardError => er
      DabinFurniture.log("코너 막음 오류: #{er.class}: #{er.message}")
    end

    # 바닥 단차 찾기: 박스 밑이 바닥에서 떠 있는 구간(현관 바닥처럼 한쪽이 낮은 곳)을 찾는다. 박스 바로 앞에서 밑으로 쏘아 바닥까지의 거리를 잰다.
    #   돌려주는 것: [[x0, x1, 떠 있는 높이], ...] (mm, 박스 왼쪽 끝 기준). 떠 있지 않으면 빈 목록
    # 박스 밑면 높이(±3)에 깔려 있는, 위를 보는 바닥 면들 [면, 그 면 좌표로 바꾸는 변환] — 박스 자리 근처 것만
    def self.floor_faces(model, plan, dd)
      z0 = plan[:origin].z
      box = Geom::BoundingBox.new
      [0.0, plan[:w]].each { |x| [0.0, dd].each { |d| box.add(plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], d * MM)) } }
      tol = 3.0 * MM; out = []
      walk = lambda do |ents, tr, depth|
        ents.each do |e|
          if e.is_a?(Sketchup::Face)
            next if e.hidden?
            next unless e.normal.transform(tr).z > 0.9
            next unless (e.vertices.first.position.transform(tr).z - z0).abs <= tol
            out << [e, tr.inverse]
          elsif (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && depth < 4
            next if e.hidden? || !e.layer.visible? || e.get_attribute(DICT, 'tab') || e.get_attribute(DICT, 'leg') || !set_tab(e).nil?
            tw = tr * e.transformation
            bb = Geom::BoundingBox.new
            (0..7).each { |i| bb.add(e.definition.bounds.corner(i).transform(tw)) }
            next if bb.max.z < z0 - tol || bb.min.z > z0 + tol
            next if bb.max.x < box.min.x || bb.min.x > box.max.x || bb.max.y < box.min.y || bb.min.y > box.max.y
            walk.call(e.definition.entities, tw, depth + 1)
          end
          break if out.size > 400
        end
      end
      walk.call(model.entities, Geom::Transformation.new, 0)
      out
    rescue StandardError => er
      DabinFurniture.log("바닥 면 찾기 오류: #{er.class}: #{er.message}")
      []
    end

    def self.sense_floor(model, plan, dd)
      w = plan[:w]; step = 20.0; vals = []; sup = nil
      down = Geom::Vector3d.new(0, 0, -1)
      x = step / 2.0
      while x < w
        best = nil
        [8.0, 45.0].each do |fw|                                    # 박스 바로 앞(박스 자신에 안 걸리는 자리)에서, 박스 밑면보다 2 위에서 밑으로 쏜다
          p0 = plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], (dd + fw) * MM).offset(Z_AXIS, 2.0 * MM)
          hit = model.raytest([p0, down], true)
          next unless hit
          dist = p0.distance(hit[0]).to_f / MM - 2.0
          best = dist if best.nil? || dist < best
        end
        best = 0.0 if best.nil? || best < 3.0 || best > 500.0      # 3 미만은 평평한 것, 500 넘으면 바닥이 아니다 (뚫린 곳)
        # 박스 앞 바닥만 낮고 박스 밑은 디딤판·바닥이 그대로 받치고 있으면(박스가 단 위에 서 있으면) 좌대는 내려가지 않는다.
        #   박스 밑면 바로 아래에서 밑으로 쏴서, 처음 닿는 면이 아래를 보면(판 속에서 나가는 것) 밑이 꽉 차 있는 것이다
        if best.positive?
          solid = 0; open = 0
          [dd - 40.0, dd * 0.5].each do |din|
            p1 = plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], din * MM).offset(Z_AXIS, -0.5 * MM)
            h2 = model.raytest([p1, down], true)
            next unless h2 && h2[1].last.is_a?(Sketchup::Face)
            tr2 = Geom::Transformation.new
            h2[1][0...-1].each { |e| tr2 *= e.transformation if e.respond_to?(:transformation) }
            nz = h2[1].last.normal.transform(tr2).z
            d2 = p1.distance(h2[0]).to_f / MM
            if nz < -0.5 && d2 < 400.0 then solid += 1 else open += 1 end
          end
          best = 0.0 if solid.positive? && open.zero?
          # 밑이 빈 껍데기로 그려진 디딤판·바닥도 있으므로, 박스 밑면 높이에 위를 보는 바닥 면이 깔려 있는지도 직접 본다
          if best.positive?
            sup ||= floor_faces(model, plan, dd)
            pw = plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], (dd - 40.0) * MM)
            ok = sup.any? do |f, inv|
              q = pw.transform(inv).project_to_plane(f.plane)
              c = f.classify_point(q)
              c == Sketchup::Face::PointInside || c == Sketchup::Face::PointOnEdge || c == Sketchup::Face::PointOnVertex
            end
            best = 0.0 if ok
          end
        end
        vals << [x, best.round]
        x += step
      end
      segs = []
      vals.each do |xc, dr|
        if segs.last && segs.last[2] == dr then segs.last[1] = xc + step / 2.0
        else segs << [xc - step / 2.0, xc + step / 2.0, dr]
        end
      end
      segs.last[1] = w if segs.last
      res = segs.select { |q| q[2].positive? && q[1] - q[0] >= 40.0 }.map { |a, b, dr| [a.round(1), b.round(1), dr.to_f] }
      DabinFurniture.log("신발장 바닥 단차: #{res.inspect}") unless res.empty?
      res
    rescue StandardError => er
      DabinFurniture.log("바닥 단차 찾기 오류: #{er.class}: #{er.message}")
      []
    end

    def self.shoe_fix(m)
      m = {} unless m.is_a?(Hash)
      { 'su' => [[m['su'].to_i, 0].max, 12].min, 'sm' => [[m['sm'].to_i, 0].max, 12].min, 'op' => m['op'].to_i == 1 ? 1 : 0, 'dw' => m['dw'].to_i == 1 ? 1 : 0, 'um' => m['um'].to_i == 1 ? 1 : 0, 'ss' => [[m['ss'].to_i, 0].max, 12].min, 'uw' => [[(m['uw'] || UM_W).to_f, 120.0].max, 400.0].min, 'ox' => [[m['ox'].to_i, 0].max, 24].min,
        'dh' => [[(m['dh'] || SH_DW).to_f, 100.0].max, 300.0].min, 'uh' => [[(m['uh'] || 1150.0).to_f, 600.0].max, 1800.0].min,
        'dz' => [[(m['dz'] || SH_OZ).to_f, 400.0].max, 2000.0].min }      # dz 중간 서랍 윗선 높이 (오픈장이 없는 통에서 서랍을 통째로 위아래로 옮긴다)      # dh 중간 서랍 앞판 높이 · uh 우산꽂이 칸 높이
    end

    def self.shoe_calc(o, w, h, dd)
      out = { parts: [], polys: [], slabs: [], rings: [], xps: [], profs: [], lofts: [], rods: [], plates: [], glows: [], outlets: [], notes: [], error: nil, info: {} }
      pt = out[:parts]
      cl = o[:cl]; cr = o[:cr]                                     # ㄱ자·ㄷ자 코너 (없으면 nil)
      # 바닥 단차 (현관 바닥처럼 박스 밑이 떠 있는 구간): 그 구간은 좌대가 낮은 바닥까지 내려가고, EP·휠라도 그쪽은 더 길어진다
      steps = (o[:steps] || []).map { |a, b, dr| [a.to_f, b.to_f, dr.to_f] }.select { |q| q[2].positive? }
      drop = lambda { |x| q = steps.find { |a, b, _| x >= a - 0.5 && x <= b + 0.5 }; q ? q[2] : 0.0 }
      epl = o[:ep_l] && !cl; epr = o[:ep_r] && !cr                 # 코너 쪽에는 EP 를 두지 않는다
      # 끝 라운드 (모든 가구 공통 설정): EP 가 있는 끝은 EP 자리에 폭 = 반지름인 둥근 기둥이 선다
      rndl, rndr, rad = DabinFurniture.rounds(o)
      rndl &&= epl; rndr &&= epr
      ewl = rndl ? rad : ET; ewr = rndr ? rad : ET
      x0 = epl ? ewl : 0.0; x1 = w - (epr ? ewr : 0.0)
      df = dd; dc = df - DT - BUMP
      # 코너 (상부장과 같은 구조): 통끼리 바로 붙고, 문 면에는 휠라 한 쪽씩이 붙어 안쪽 모서리에서 ㄱ자로 만난다.
      #   la/rb = 휠라가 시작하는 자리 · ca/cb = 끝 통의 옆판이 가는 자리 · 문은 x0..x1 에서 나눈다
      bk = DT + BUMP
      la = x0; rb = x1; ca = nil; cb = nil
      if cl
        if cl[:t] == :butt then sa = [cl[:x].to_f, 0.0].max; la = sa; ca = sa - bk; x0 = sa + SH_FIL
        else la = cl[:bw].to_f - bk; ca = 0.0; x0 = cl[:bw].to_f + SH_FIL
        end
      end
      if cr
        if cr[:t] == :butt then sb0 = w - [cr[:x].to_f, 0.0].max; rb = sb0; cb = sb0 + bk; x1 = sb0 - SH_FIL
        else rb = w - cr[:bw].to_f + bk; cb = w; x1 = w - cr[:bw].to_f - SH_FIL
        end
      end
      # 하부 띄움일 때의 코너: 밑이 뚫려 보이지 않게, 휠라 자리에 EP 판이 바닥까지 내려와 막는다. 통은 그 EP 안쪽에서 끝난다 (코너 안쪽으로 더 들어가지 않는다)
      cepl = cl && o[:float] ? true : false; cepr = cr && o[:float] ? true : false
      if cepl
        la = x0 - ET; ca = nil
      end
      if cepr
        rb = x1 + ET; cb = nil
      end
      epb = o.key?(:ep_back) ? o[:ep_back] : (DabinFurniture.respond_to?(:ep_back?) && DabinFurniture.ep_back?)
      epm = epb ? 2.0 - ET : GAP
      epml = rndl ? GAP : epm; epmr = rndr ? GAP : epm             # 둥근 EP 는 늘 문 앞선까지 나온다 (문이 덮지 않는다)
      if h < 600.0 then out[:error] = '박스가 낮습니다. 신발장은 높이 600 이상의 박스에 만듭니다.'
      elsif x1 - x0 < 300.0 then out[:error] = (cl || cr) ? '코너를 빼면 남는 가로가 300 보다 좁습니다.' : '박스가 좁습니다 (가로 300 이상).' + DabinFurniture.round_hint(rndl, rndr, rad)
      elsif dd < 250.0 then out[:error] = '박스가 얕습니다 (깊이 250 이상).'
      end
      return out if out[:error]
      if o[:empty]
        out[:error] = "통이 없습니다 — 통 수의 '+'를 눌러 통을 넣으세요 ('자동' = 가로에 맞춰 한 번에 채우기)."
        out[:info] = { n: 0, nf: 0, half: nil, mw: 0.0, mods: [], doors: [], df: df }
        return out
      end
      ml = o[:mould]
      hb = ml == 'none' ? h : h - MH
      dtop = { 'none' => h - 2.0, 'in' => h - 20.0, 'surround' => h - MH - GAP }[ml] || h - 2.0
      flo = o[:float] ? true : false
      fl = flo ? [[(o[:fh] || SH_FL).to_f, 80.0].max, 400.0].min : 0.0
      zb = flo ? fl : PL                                           # 통 밑면
      dz0 = flo ? fl : PL_SHOW                                     # 문 아랫선
      n = count(o, x1 - x0)
      nf = n
      half = %w[l r].include?(o[:half].to_s) ? o[:half].to_s : nil
      unit = (x1 - x0) / (nf + (half ? 0.5 : 0.0))
      ws = Array.new(nf, unit)
      if half
        hi = half == 'l' ? 0 : nf
        hi = [[o[:hpos].to_i, 0].max, nf].min if o[:hpos] && o[:hpos].to_i >= 0
        ws.insert(hi, unit / 2.0)
      end
      n = ws.size
      oz = [[(o[:oz] || SH_OZ).to_f, zb + 300.0].max, 1400.0].min
      oh = [[(o[:oh] || SH_OH).to_f, 200.0].max, 600.0].min
      nok = hb - (oz + oh) >= 300.0                               # 오픈장 위에 문 달 자리가 남아야 한다
      md = (0...n).map { |k| shoe_fix(o[:mods][k]) }
      out[:notes] << '박스가 낮아서 오픈장을 넣지 못했습니다 (오픈장 위로 300 이상 남아야 합니다).' if !nok && md.any? { |m| m['op'] == 1 }
      # 오픈장은 문 한 짝 자리(한 칸) 단위로 열린다: 오픈장을 켠 통은 통째로, '한 칸 추가'를 누른 만큼 오른쪽 옆 통으로 한 칸씩 더 (오른쪽이 끝나면 왼쪽으로)
      dns = ws.map { |mw| mw < unit - 1.0 || mw < 400.0 ? 1 : 2 }      # 신발장은 한 통에 문 두 짝 (반통 · 폭 400 미만인 통만 한 짝)
      first = []; acc = 0
      dns.each { |d| first << acc; acc += d }
      copen = Array.new(acc, false)
      if nok
        n.times do |k|
          next unless md[k]['op'] == 1
          a = first[k]; b = a + dns[k] - 1
          (a..b).each { |c| copen[c] = true }
          # ('옆으로 넓히기'는 뺐다: 오픈장은 켠 통에만 생기고, 그 통에서 끄면 그 통에서는 다 빠진다. 전에 저장된 넓히기 값은 쓰지 않는다)
        end
      end
      mods = []; doors = []; kickp = nil
      gh0 = zb + T; gh1 = hb - T                                   # 선반 눈금: 통 안쪽 전체 높이를 sn + 1 등분
      gsn = o[:sn].to_i.positive? ? o[:sn].to_i : [((gh1 - gh0) / 200.0).floor - 1, 0].max
      gsn = [gsn, ((gh1 - gh0) / 110.0).floor - 1].min
      grid = (1..[gsn, 0].max).map { |q| gh0 + (gh1 - gh0) * q / (gsn + 1.0) }
      strips = Hash.new { |hh2, kk| hh2[kk] = [] }                 # 통을 넘어 한 장으로 이어 붙일 판: [이름, 종류, d0, d1, z0, z1] => [[xa, xb], ...]
      glow_x = []
      n.times do |k|
        m = md[k]; mw = ws[k]
        xa = x0 + ws[0, k].sum; xb = xa + mw
        ia = xa + T; ib = xb - T; mid = (xa + xb) / 2.0
        dl = xa + (k.zero? && epl ? epml : GAP / 2.0); dr = xb - (k == n - 1 && epr ? epmr : GAP / 2.0)
        tag = "#{k + 1}통#{mw < unit - 1.0 ? '(반통)' : ''}"
        dn = dns[k]
        dww = (dr - dl - GAP * (dn - 1)) / dn
        spa = dl + dww; spb = spa + GAP                             # 두 짝일 때 문과 문 사이 (왼쪽 문 끝 · 오른쪽 문 시작)
        mid = (spa + spb) / 2.0 if dn == 2
        # 코너 끝 통: 통(몸통)은 코너 안쪽까지 더 들어가고, 문은 휠라 다음부터 달린다
        cnl = k.zero? && !ca.nil?; cnr = k == n - 1 && !cb.nil?
        dxa = xa; dxb = xb                                          # 문이 달리는 범위의 끝
        xa = ca if cnl
        xb = cb if cnr
        ia = xa + T; ib = xb - T
        co = copen[first[k], dn]                                    # 이 통의 문 칸마다 오픈장인가
        any = co.any?; ol = co.first; orr = co.last
        opl = ol && first[k].positive? && copen[first[k] - 1]       # 왼쪽 옆 통의 오픈장과 이어지는가
        opr = orr && first[k] + dn < acc && copen[first[k] + dn]
        oxa = ol ? (cnl ? dxa : xa) : mid; oxb = orr ? (cnr ? dxb : xb) : mid      # 이 통에서 오픈장이 차지하는 가로 (코너 쪽은 문 범위까지만)
        ea, eb = ol ? [spb - T, spb] : [spa, spa + T]      # 문 한 칸만 오픈장일 때 가운데 끝 판 자리 (닫힌 쪽 문에 안 걸리게 오픈장 쪽으로)
        na = ol ? (cnl ? dxa + T : (opl ? xa : ia)) : eb            # 오픈장 안쪽 (판이 놓이는 범위)
        nb = orr ? (cnr ? dxb - T : (opr ? xb : ib)) : ea
        z0 = zb + T; z1 = hb - T
        dw = m['dw'] == 1 && z1 - z0 > 700.0
        cd = dc - SH_CR                                             # 목찬넬 면 (통 앞에서 들어간 자리)
        chn = any && o[:ch] ? true : false                          # 목찬넬: 오픈장 위·아래 문을 손잡이 없이, ㄴ자로 판 홈에 손을 넣어 연다
        # 앞면 나누기: 아래 문 윗선 lo · 서랍 앞판 dq · 위 문 아랫선 up (오픈장·서랍이 없으면 문 한 장)
        lo = nil; up = nil; dq = nil; dqin = false; zl = z1; zu = nil
        if any
          lo = oz - T - 2.0; up = oz + oh + T + 2.0; zl = oz - T; zu = oz + oh + T
          if chn
            up += SH_CH
            strips[["목찬넬(위) #{k}", :face, cd - T, cd, oz + oh + T, up + 50.0]] << [oxa, oxb]
            strips[["목찬넬(위) 턱 #{k}", :face, cd, dc, up + 32.0, up + 50.0]] << [oxa, oxb]
            zu = up + 50.0
            lo -= SH_CH
            strips[["목찬넬(아래) #{k}", :face, cd - T, cd, lo - 50.0, oz - T]] << [oxa, oxb]
            strips[["목찬넬(아래) 턱 #{k}", :face, cd, dc, lo - 50.0, lo - 32.0]] << [oxa, oxb]
            zl = lo - 50.0
          end
          if dw                                                     # 중간 서랍은 문 안쪽의 속서랍: 오픈장 바로 밑, 아래 문 뒤에 들어간다
            dq = [zl - m['dh'], zl]; dqin = true; zl = dq[0] - SH_GRIP - T
          end
        elsif dw
          mz = [[m['dz'], z0 + 400.0].max, z1 - 400.0].min
          # 오픈장이 없는 통의 중간 서랍은 문 안쪽에 들어가는 속서랍이다 (문은 한 장 그대로). 밑을 잡아 여니까 앞판 밑으로 손 넣는 틈을 둔다
          dq = [mz - m['dh'], mz]; dqin = true; zl = dq[0] - SH_GRIP - T; zu = mz + T
          pt << ["#{tag} 서랍 윗판", :body, ia, ib, BACK, dc - 20.0, mz, mz + T]
        end
        # 옆판: 오픈장이 닿는 쪽은 그 높이에서 끊는다. 옆 통과 이어지면 그 사이 옆판은 없다. 오픈장 끝의 옆판은 겉 색으로 문 면까지
        [['왼쪽', xa, ia, ol && !cnl, opl], ['오른쪽', ib, xb, orr && !cnr, opr]].each do |sd, a, b, opn, merged|
          if opn
            if chn                                                  # 목찬넬 자리만큼 옆판 앞이 따져 있다
              pt << ["#{tag} 옆판(#{sd}) 아래", :body, a, b, 0.0, dc, zb, lo - 50.0]
              pt << ["#{tag} 옆판(#{sd}) 아래 따냄", :body, a, b, 0.0, cd - T, lo - 50.0, oz - T]
            else
              pt << ["#{tag} 옆판(#{sd}) 아래", :body, a, b, 0.0, dc, zb, oz - T]
            end
            if chn
              pt << ["#{tag} 옆판(#{sd}) 위 따냄", :body, a, b, 0.0, cd - T, oz + oh + T, up + 50.0]
              pt << ["#{tag} 옆판(#{sd}) 위", :body, a, b, 0.0, dc, up + 50.0, hb]
            else
              pt << ["#{tag} 옆판(#{sd}) 위", :body, a, b, 0.0, dc, oz + oh + T, hb]
            end
            pt << ["#{tag} 오픈장 옆판(#{sd})", :face, a, b, 0.0, df, oz - T, oz + oh + T] unless merged
          else
            pt << ["#{tag} 옆판(#{sd})", :body, a, b, 0.0, dc, zb, hb]
          end
        end
        pt << ["#{tag} 밑판", (flo ? :face : :body), ia, ib, 0.0, dc, zb, z0]
        pt << ["#{tag} 윗판", :body, ia, ib, 0.0, dc, z1, hb]
        if any
          pt << ["#{tag} 뒷판 아래", :back, ia, ib, 0.0, BACK, z0, oz - T]
          pt << ["#{tag} 뒷판 위", :back, ia, ib, 0.0, BACK, oz + oh + T, z1]
          unless ol && orr                                          # 문 한 칸만 오픈장인 통: 가운데에 오픈장 끝 판이 서고, 닫힌 쪽은 뒷판이 이어진다
            pt << ["#{tag} 오픈장 끝 판", :face, ea, eb, 0.0, df, oz - T, oz + oh + T]
            pt << ["#{tag} 뒷판 가운데", :back, (ol ? eb : ia), (ol ? ib : ea), 0.0, BACK, oz - T, oz + oh + T]
          end
          if ol && cnl                                              # 코너 쪽 끝: 문 범위가 시작하는 자리에 오픈장 끝 판이 서고, 그 뒤 코너 안쪽은 뒷판이 이어진다
            pt << ["#{tag} 오픈장 끝 판(코너)", :face, dxa, dxa + T, 0.0, df, oz - T, oz + oh + T]
            pt << ["#{tag} 뒷판 가운데(코너)", :back, ia, dxa, 0.0, BACK, oz - T, oz + oh + T] if dxa - ia > 1.0
          end
          if orr && cnr
            pt << ["#{tag} 오픈장 끝 판(코너)", :face, dxb - T, dxb, 0.0, df, oz - T, oz + oh + T]
            pt << ["#{tag} 뒷판 가운데(코너)", :back, dxb, ib, 0.0, BACK, oz - T, oz + oh + T] if ib - dxb > 1.0
          end
          strips[['오픈장 바닥판', :face, 0.0, df, oz - T, oz]] << [na, nb]
          strips[['오픈장 천장판', :face, 0.0, df, oz + oh, oz + oh + T]] << [na, nb]
          strips[['오픈장 뒷판', :face, 0.0, T, oz, oz + oh]] << [na, nb]
          glow_x << [na, nb]
        else
          pt << ["#{tag} 뒷판", :back, ia, ib, 0.0, BACK, z0, z1]
        end
        if dq && dqin
          wia = cnl ? dxa : ia; wib = cnr ? dxb : ib                # 서랍은 문이 열리는 범위 안에만
          fa = wia + SP + 2.0; fb = wib - SP - 2.0
          pt << ["#{tag} 서랍 밑판", :body, ia, ib, BACK, dc - 20.0, zl, zl + T]
          pt << ["#{tag} 서랍 목대(왼쪽)", :body, wia, wia + SP, BACK, dc - DR_IN, zl + T, dq[1]]          # 경첩을 피하는 덧판
          pt << ["#{tag} 서랍 목대(오른쪽)", :body, wib - SP, wib, BACK, dc - DR_IN, zl + T, dq[1]]
          pt << ["#{tag} 서랍 앞판", :body, fa, fb, dc - DR_IN - T, dc - DR_IN, dq[0], dq[1] - 2.0]
          ba = dq[0] + 6.0; bb = dq[1] - 24.0
          if Closet.rail_ok?(fa - 2.0, fb + 2.0, dq[0], dq[1] - 2.0, dc - DR_IN - T + DT)      # 서랍통 · 언더레일 (하부장 서랍과 같은 것). 자리가 모자라면 예전처럼 통만
            (out[:drawers] ||= []) << { name: "#{tag} 서랍 앞판", a: fa - 2.0, b: fb + 2.0, z0: dq[0], z1: dq[1] - 2.0, base: dq[0], low: false, inner: false, df: dc - DR_IN - T + DT }
          else
            pt << ["#{tag} 서랍 통 옆(왼쪽)", :drw, fa + 4.0, fa + 16.0, BACK + 20.0, dc - DR_IN - T, ba, bb]
            pt << ["#{tag} 서랍 통 옆(오른쪽)", :drw, fb - 16.0, fb - 4.0, BACK + 20.0, dc - DR_IN - T, ba, bb]
            pt << ["#{tag} 서랍 통 바닥", :drw, fa + 16.0, fb - 16.0, BACK + 20.0, dc - DR_IN - T, ba, ba + 12.0]
            pt << ["#{tag} 서랍 통 뒤", :drw, fa + 16.0, fb - 16.0, BACK + 20.0, BACK + 32.0, ba + 12.0, bb]
          end
          dqx = [fa, fb]
        elsif dq
          qa = any ? [ia, oxa].max : ia; qb = any ? [ib, oxb].min : ib          # 서랍은 오픈장이 있는 칸 밑에만
          fa = any && !ol ? spb : dl; fb = any && !orr ? spa : dr
          pt << ["#{tag} 서랍 밑판", :body, ia, ib, BACK, dc - 20.0, zl, zl + T]
          pt << ["#{tag} 서랍 손 넣는 자리", :face, qa, qb, dc - T, dc, lo, dq[0]]
          pt << ["#{tag} 서랍 앞판", :door, fa, fb, df - DT, df, dq[0], dq[1]]
          sa = qa + 6.0; sb = qb - 6.0; ba = dq[0] + 6.0; bb = dq[1] - 24.0
          if Closet.rail_ok?(qa, qb, dq[0], dq[1], df)
            (out[:drawers] ||= []) << { name: "#{tag} 서랍 앞판", a: qa, b: qb, z0: dq[0], z1: dq[1], base: dq[0], low: false, inner: false, df: df }
          else
            pt << ["#{tag} 서랍 통 옆(왼쪽)", :drw, sa, sa + 12.0, BACK + 20.0, df - DT, ba, bb]
            pt << ["#{tag} 서랍 통 옆(오른쪽)", :drw, sb - 12.0, sb, BACK + 20.0, df - DT, ba, bb]
            pt << ["#{tag} 서랍 통 바닥", :drw, sa + 12.0, sb - 12.0, BACK + 20.0, df - DT, ba, ba + 12.0]
            pt << ["#{tag} 서랍 통 뒤", :drw, sa + 12.0, sb - 12.0, BACK + 20.0, BACK + 32.0, ba + 12.0, bb]
          end
          dqx = [fa, fb]
        end
        # 안쪽: 아래 구간(z0~zl) · 위 구간(zu~z1). 우산꽂이는 아래 구간의 왼쪽에 선반 없는 긴 칸 (철망 걸이 + 물받이)
        ca = ia; um = false; zc = zl; ux = nil
        if m['um'] == 1 && zl - z0 >= 600.0
          um = true
          if zl - z0 > m['uh'] + 200.0                              # 우산칸은 정한 높이까지만. 그 위는 통 전체 폭의 선반
            zc = z0 + m['uh']
            pt << ["#{tag} 우산칸 윗판", :body, ia, ib, BACK, dc - 20.0, zc, zc + T]
          end
          if ib - ia >= m['uw'] + 220.0
            ux = ia + m['uw']
            pt << ["#{tag} 우산칸 칸막이", :body, ux, ux + T, BACK, dc - 20.0, z0, zc]
            ca = ux + T
          else
            ux = ib; ca = ib
          end
          # 우산꽂이: 옆판에 붙는 철망 걸이 2단 (위·아래 테 두 줄 + 세로 살) — 우산을 세워 끼운다. 바닥에는 물받이
          ra = BACK + 40.0; rb2 = [ra + 240.0, dc - 40.0].min; rw = [ux - ia - 20.0, 130.0].min
          [[z0 + 330.0, '아래'], [z0 + 680.0, '위']].each do |rz, rn|
            next if rz + 100.0 > zc
            [0.0, 80.0].each_with_index do |dz, qi|
              pt << ["#{tag} 우산꽂이(#{rn}) 테 #{qi + 1} 앞", :metal, ia, ia + rw, rb2 - 5.0, rb2, rz + dz, rz + dz + 5.0]
              pt << ["#{tag} 우산꽂이(#{rn}) 테 #{qi + 1} 뒤", :metal, ia, ia + rw, ra, ra + 5.0, rz + dz, rz + dz + 5.0]
              pt << ["#{tag} 우산꽂이(#{rn}) 테 #{qi + 1} 옆", :metal, ia + rw - 5.0, ia + rw, ra + 5.0, rb2 - 5.0, rz + dz, rz + dz + 5.0]
            end
            [ra, (ra + rb2) / 2.0 - 2.5, rb2 - 5.0].each_with_index { |dd2, qi| pt << ["#{tag} 우산꽂이(#{rn}) 살 #{qi + 1}", :metal, ia + rw - 5.0, ia + rw, dd2, dd2 + 5.0, rz + 5.0, rz + 80.0] }
          end
          pt << ["#{tag} 우산 물받이", :metal, ia + 8.0, ux - 8.0, BACK + 20.0, dc - 40.0, z0, z0 + 25.0]
        end
        nss = []; cells = []
        zones = [[ca, z0, zc, '아래'], [ia, zu, z1, '위']]
        zones << [ia, zc + T, zl, '가운데'] if zc < zl
        zones.each_with_index do |(sx, za, ze, zn), qi|
          next if za.nil? || ib - sx < 100.0
          # 선반 수: 아래 구간 = ss, 그 위 구간(우산꽂이 위 · 오픈장 위) = su. 0 이면 높이에 맞춰 자동
          zk = { '아래' => 'a', '가운데' => 'm', '위' => 'u' }[zn]
          cells << [zk, sx, ib, za, ze]
          # 선반은 모든 통이 같은 높이 눈금에 놓인다 (통 안쪽 전체 높이를 같은 간격으로 나눈 자리). 그래서 오픈장·서랍이 있어도 옆 통과 선반 높이가 맞는다.
          # 칸의 위·아래 판에 90 보다 가까운 눈금은 건너뛴다
          zs2 = grid.select { |zz| zz > za + 90.0 && zz < ze - 90.0 }
          nss << zs2.size
          zs2.each_with_index { |zz, q| pt << ["#{tag} #{zn} 선반 #{q + 1}", :body, sx, ib, BACK, dc - 20.0, zz - T / 2.0, zz + T / 2.0] }
        end
        # 문: 통 폭이 600 을 넘으면 두 짝. 오픈장이 있는 칸은 위·아래로 나뉘고, 없는 칸은 문 한 장. 손잡이는 붙박이장과 같다 (두 짝이면 오른쪽 문에만)
        dn.times do |q|
          split = any ? co[q] : !lo.nil?
          segs = split ? [[dz0, lo, '아래 '], [up, dtop, '위 ']] : [[dz0, dtop, '']]
          nh = chn && co[q]                                        # 목찬넬 칸의 문에는 손잡이가 없다
          segs.each do |sa2, sb2, nm|
            next if sb2 - sa2 < 100.0
            a = dl + (dww + GAP) * q; b = a + dww
            left = (dn == 2 && q == 1) || (dn == 1 && (xa + xb) / 2.0 > (x0 + x1) / 2.0)
            e = left ? a : b; sg = left ? 1.0 : -1.0
            dre = [a, b, sa2, sb2, e, sg, false]
            doors << dre
            pt << ["#{tag} #{nm}문 #{q + 1}", :door, a, b, df - DT, df, sa2, sb2]
            # 경첩 (붙박이장과 같은 것): 손잡이 반대쪽 통 옆판에, 선반을 피한 높이에 단다 → 문 열기 버튼으로 열린다
            hleft = !left
            Closet.hinge_zs(out, (hleft ? ia : ib), (hleft ? 1 : -1), dc, sa2, sb2).each do |hz|
              (out[:hinges] ||= []) << { x: (hleft ? ia : ib), sg: (hleft ? 1 : -1), z: hz, d: dc, door: "#{tag} #{nm}문 #{q + 1}", px: (hleft ? a + 7.5 : b - 7.5), py: df - DT + 10.5, mxa: 90.0 }
            end
            next if nh || (dn == 2 && q.zero?) || o[:handle] == 'none'
            sh = SHAPES[o[:handle]] || SHAPES['ikea']
            hl = [sh[:len], sb2 - sa2 - 120.0].min
            next if hl < 60.0
            hz = [[1000.0, sa2 + hl / 2.0 + 60.0].max, sb2 - hl / 2.0 - 60.0].min
            dre[6] = true; dre << (hz - hl / 2.0).round(1) << (hz + hl / 2.0).round(1)      # 그림에 이 문의 손잡이 높이를 그대로 그린다 (위 문·아래 문 따로)
            out[:plates] << { name: "#{tag} #{nm}문 #{q + 1} #{sh[:name]}", e: e, sg: sg, df: df, z0: hz - hl / 2.0, z1: hz + hl / 2.0, shape: sh }
            out[:info][:hz] = [hz - hl / 2.0, hz + hl / 2.0]
          end
        end
        mods << { x: [xa, xb], dn: dn, dw: dww.round(1), op: any, drw: dq ? true : false, um: (um ? [ia, ux, z0, zc] : nil), ns: nss, cells: cells.map { |c| [c[0]] + c[1, 4].map { |v| v.round(1) } }, nz: (any ? [oz, oz + oh] : nil), nx: (any ? [na, nb] : nil), dq: dq, dqx: dqx }
      end
      # 통을 넘어 이어지는 판(오픈장 바닥·천장·뒷판, 목찬넬)은 한 장으로 붙인다 — 통 사이에 선이 생기지 않게
      merge = lambda do |list|
        res = []
        list.sort.each { |a, b| res.last && a - res.last[1] < 0.6 ? res.last[1] = [res.last[1], b].max : res << [a, b] }
        res
      end
      grouped = Hash.new { |hh2, kk| hh2[kk] = [] }
      strips.each { |(nm, kind, d0, d1, za, zc2), xs| grouped[[nm.sub(/ \d+\z/, ''), kind, d0, d1, za, zc2]].concat(xs) }
      grouped.each do |(nm, kind, d0, d1, za, zc2), xs|
        merge.call(xs).each_with_index { |(a, b), qi| pt << ["#{nm}#{qi.zero? ? '' : " #{qi + 1}"}", kind, a, b, d0, d1, za, zc2] }
      end
      merge.call(glow_x).each_with_index do |(a, b), qi|
        out[:glows] << { name: "오픈장 간접등#{qi.zero? ? '' : " #{qi + 1}"}", pts: [[a, T + 1.5, oz + oh - 1.0], [b, T + 1.5, oz + oh - 1.0], [b, T + 1.5, oz + 1.0], [a, T + 1.5, oz + 1.0]] } if o[:lo]
      end
      # EP 는 하부 띄움이어도 바닥까지 내려온다
      pt << (rndl ? ['EP(왼쪽) 라운드', :ep, 0.0, ewl, 0.0, df, -drop.call(ewl / 2.0), h, DabinFurniture.round_mark(:l, rad)] : ['EP(왼쪽)', :ep, 0.0, ET, 0.0, (epb ? dc : df), -drop.call(ET / 2.0), h]) if epl
      pt << (rndr ? ['EP(오른쪽) 라운드', :ep, w - ewr, w, 0.0, df, -drop.call(w - ewr / 2.0), h, DabinFurniture.round_mark(:r, rad)] : ['EP(오른쪽)', :ep, w - ET, w, 0.0, (epb ? dc : df), -drop.call(w - ET / 2.0), h]) if epr
      if ml != 'none'
        inm = ml == 'in'
        md0, md1 = inm ? [df - DT - 18.0, df - DT] : [df - DT, df]
        mx0 = cepl ? (!inm && epb ? la : x0) : (cl ? la : (!inm && epb && !rndl ? 0.0 : x0))      # (둥근 EP 는 맨 위까지 올라가고, 몰딩은 그 안쪽에서 끝난다)
        mx1 = cepr ? (!inm && epb ? rb : x1) : (cr ? rb : (!inm && epb && !rndr ? w : x1))
        pt << [inm ? '속몰딩' : '서라운딩 몰딩', :mould, mx0, mx1, md0, md1, h - MH, h]
        # 윗면 막음의 가로: 코너에서는 몰딩이 휠라부터 시작해도, 윗면은 통이 가는 데까지(멍장은 벽까지 · 맞붙는 쪽은 옆 장 윗면 앞까지) 덮는다 — 위에서 볼 때 코너가 비지 않게
        cin = inm ? DT + 18.0 : DT
        tx0 = mx0; tx1 = mx1
        if cl
          if cl[:t] == :blind then tx0 = 0.0
          elsif !cepl then tx0 = [cl[:x].to_f, 0.0].max - cin
          end
        end
        if cr
          if cr[:t] == :blind then tx1 = w
          elsif !cepr then tx1 = w - [cr[:x].to_f, 0.0].max + cin
          end
        end
        tx0 = -o[:dgl][:g].to_f if o[:dgl] && (cl.nil? || cl[:t] == :butt)      # 모서리만 맞닿는 ㄱ자: 구석까지 한 장으로
        tx1 = w + o[:dgr][:g].to_f if o[:dgr] && (cr.nil? || cr[:t] == :butt)
        # 윗면 막음: 몰딩이 있어도 장 위가 비어 보이지 않게 맨 위를 판으로 덮는다 (모든 가구 윗면 통일).
        #   모서리만 맞닿는 ㄱ자의 구석까지 덮을 때는 몰딩 자리(앞쪽)의 한 칸까지 한 장(한 묶음)으로 이어서 만든다 — 작은 조각이 따로 생기지 않게
        tabl = nil; tabr = nil
        if o[:dgl] && (cl.nil? || cl[:t] == :butt) && o[:dgl][:d].to_f - md0 > 1.0
          xb = cl ? [cl[:x].to_f, 0.0].max : 0.0
          tabl = [cl ? xb - (df - md0) : tx0, xb, o[:dgl][:d].to_f]
        end
        if o[:dgr] && (cr.nil? || cr[:t] == :butt) && o[:dgr][:d].to_f - md0 > 1.0
          xa = w - (cr ? [cr[:x].to_f, 0.0].max : 0.0)
          tabr = [xa, cr ? xa + (df - md0) : tx1, o[:dgr][:d].to_f]
        end
        # 옆 신발장 윗면과 맞닿는 선은 숨긴다 (위에서 볼 때 두 장의 윗면이 한 판처럼 이어져 보이게)
        hid = (out[:hide] ||= [])
        hid << [tx0, 0.0, tx0, md0] if cl && cl[:t] == :butt && !cepl
        hid << [tx1, 0.0, tx1, md0] if cr && cr[:t] == :butt && !cepr
        hid << [tx0, md0, tabl[0], md0] << [tabl[0], md0, tabl[0], tabl[2]] if tabl && tabl[0] > tx0 + 0.01
        hid << [tabr[1], md0, tx1, md0] << [tabr[1], md0, tabr[1], tabr[2]] if tabr && tabr[1] < tx1 - 0.01
        if tabl || tabr
          pg = [[tx0, 0.0], [tx1, 0.0]]
          if tabr
            pg += (tabr[1] >= tx1 - 0.01 ? [[tx1, tabr[2]]] : [[tx1, md0], [tabr[1], md0], [tabr[1], tabr[2]]]) + [[tabr[0], tabr[2]], [tabr[0], md0]]
          else
            pg << [tx1, md0]
          end
          if tabl
            pg += [[tabl[1], md0], [tabl[1], tabl[2]]] + (tabl[0] <= tx0 + 0.01 ? [[tx0, tabl[2]]] : [[tabl[0], tabl[2]], [tabl[0], md0], [tx0, md0]])
          else
            pg << [tx0, md0]
          end
          out[:slabs] << ['윗면 막음', :body, pg, h - T, h]
        else
          pt << ['윗면 막음', :body, tx0, tx1, 0.0, md0, h - T, h]
        end
      end
      # 모서리만 맞닿는 ㄱ자의 구석: 위에서 볼 때 비지 않게 윗면만 판으로 덮는다 (박스 밖, 옆 장 뒤쪽 구석)
      #   몰딩이 있으면 윗면 막음 판 자체를 구석까지 늘려 한 장으로 덮고(가운데 선이 안 생기게), 몰딩 자리(앞쪽 띠)만 따로 덮는다 (휠라로 만나는 코너면 옆 장 윗면이 그 띠를 이미 덮으므로 모서리 한 칸만). 몰딩이 없으면 구석만 판으로 덮는다
      dgl = o[:dgl] && (cl.nil? || cl[:t] == :butt) ? o[:dgl] : nil
      dgr = o[:dgr] && (cr.nil? || cr[:t] == :butt) ? o[:dgr] : nil
      if ml == 'none'
        pt << ['윗면 막음(구석 왼쪽)', :body, -dgl[:g].to_f, 0.0, 0.0, dgl[:d].to_f, h - T, h] if dgl
        pt << ['윗면 막음(구석 오른쪽)', :body, w, w + dgr[:g].to_f, 0.0, dgr[:d].to_f, h - T, h] if dgr
      else
        nil                                                       # (몰딩이 있을 때의 구석은 위에서 윗면 막음 한 장에 이어서 만들었다)
      end
      if ml == 'none' && flo                                     # 몰딩 없음 + 하부 띄움: 멍장 자리(통이 없는 코너)는 윗면만 판으로 덮는다
        pt << ['윗면 막음(코너 왼쪽)', :body, 0.0, la, 0.0, dc, h - T, h] if cl && cl[:t] == :blind && la > 1.0
        pt << ['윗면 막음(코너 오른쪽)', :body, rb, w, 0.0, dc, h - T, h] if cr && cr[:t] == :blind && w - rb > 1.0
      end
      if flo
        # 하부 간접등: 신발장 밑면에서 아래로 내려오는 빛 (뒷벽에, 띄운 높이만큼 · 가로는 EP 안쪽 폭만큼)
        if o[:lf]                                                  # 바닥이 낮은 구간은 빛도 그 바닥까지 내려온다
          cuts = ([x0, x1] + steps.flat_map { |a, b, _| [a, b] }.select { |v| v > x0 + 1.0 && v < x1 - 1.0 }).sort.uniq
          cuts.each_cons(2).with_index do |(a, b), qi|
            zb2 = -drop.call((a + b) / 2.0) + 1.0
            out[:glows] << { name: "하부 간접등#{qi.zero? ? '' : " #{qi + 1}"}", pts: [[a, 2.0, fl - 1.0], [b, 2.0, fl - 1.0], [b, 2.0, zb2], [a, 2.0, zb2]] }
          end
        end
      else
        if steps.empty?
          pt << ['좌대', :kick, la, rb, 0.0, df - PL_IN, 0.0, PL]
        else                                                       # 단차 구간: 좌대 한 장이 그 구간만 낮은 바닥까지 내려간다 (두 장으로 나누지 않는다)
          cuts = ([la, rb] + steps.flat_map { |a, b, _| [a, b] }.select { |v| v > la + 1.0 && v < rb - 1.0 }).sort.uniq
          prof = []
          cuts.each_cons(2) { |a, b| zb2 = -drop.call((a + b) / 2.0); prof << [a, zb2] << [b, zb2] }
          prof = prof.each_with_object([]) { |q, acc| acc << q unless acc.last == q }
          prof = prof.each_with_index.reject { |q, qi| qi.positive? && qi < prof.size - 1 && prof[qi - 1][1] == q[1] && prof[qi + 1][1] == q[1] }.map(&:first)
          kp = prof + [[rb, PL], [la, PL]]
          out[:polys] << ['좌대', :kick, kp, 0.0, df - PL_IN]
          kickp = kp
        end
      end
      # 코너 휠라: 통 앞에 바로 붙는 막음판 (문 면). 맨 위까지 (서라운딩이면 몰딩 밑까지)
      ftop = ml == 'surround' ? h - MH : h
      [[cl, '왼쪽', la, x0], [cr, '오른쪽', x1, rb]].each do |c, side, a, b|
        next unless c
        if flo                                                     # 하부 띄움: 휠라 대신 바닥까지 내려오는 EP 판
          pt << ["EP(코너 #{side})", :ep, a, b, 0.0, (epb ? dc : df), -drop.call((a + b) / 2.0), h]
          out[:notes] << "#{side} 끝: 코너 — 하부 띄움이라 휠라 자리에 EP 판이 바닥까지 내려옵니다."
          next
        end
        pt << ["휠라(#{side})", :face, a, b, df - DT, df, -drop.call((a + b) / 2.0), ftop]
        out[:notes] << (c[:t] == :butt ? "#{side} 끝: 코너 — 통은 옆 신발장 통에 바로 붙고, 문 쪽에 휠라 #{SH_FIL.round} 이 들어갑니다." : "#{side} 끝: 코너장 — 통은 벽까지 가고 옆 신발장에 가려지는 #{c[:bw].round} 은 멍장이 됩니다. 문 쪽에 휠라 #{SH_FIL.round}.")
      end
      out[:info] = { n: n, nf: nf, half: half, mw: unit.round(1), mods: mods, doors: doors, df: df, hz: out[:info][:hz], kickp: kickp, sn: gsn }
      out[:notes] << "바닥 단차: #{steps.map { |a, b, dr| "#{a.round}~#{b.round} 구간이 #{dr.round} 낮음" }.join(' · ')} — #{flo ? 'EP 가 그쪽은 낮은 바닥까지 내려갑니다' : '좌대가 낮은 바닥까지 내려갑니다'}." unless steps.empty?
      out[:notes] << "온통 #{nf}개#{half ? ' + 반통 1개' : ''} · 온통 폭 #{unit.round}#{flo ? " · 하부 띄움 #{fl.round}" : ''}#{copen.any? ? " · 오픈장 바닥 #{oz.round} · 높이 #{oh.round} · #{copen.count(true)}칸" : ''}"
      out
    end

    # 계산. 돌려주는 것: { parts:, polys:, rods:, plates:, notes:, error:, info: }
    # 이 서랍에 언더레일 + 서랍통이 들어갈 자리가 되는가 (Lower::Build::Rail.drawers 가 건너뛰는 조건과 같다 — 건너뛰면 통이 사라지므로 미리 본다)
    def self.rail_ok?(a, b, z0, z1, dfp)
      return false unless defined?(Lower::Build::Rail) && Lower::Build::Rail.respond_to?(:drawers)
      return false if b - a < 200.0
      return false unless 250.0 + 3.0 <= dfp - DT - BUMP - BACK - 5.0
      [z1 - (z0 + 36.0) - 35.0, 200.0].min >= 45.0
    end

    def self.calc(o, w, h, dd)
      return shoe_calc(o, w, h, dd) if o[:shoe]
      out = { parts: [], polys: [], slabs: [], rings: [], xps: [], profs: [], lofts: [], rods: [], plates: [], notes: [], error: nil, info: {} }
      pt = out[:parts]
      # 맨 끝 통이 화장대면 그쪽 끝 EP 는 따로 두지 않는다 (화장대 통의 옆판이 곧 EP 라서 한 장이면 된다)
      epl = o[:ep_l]; epr = o[:ep_r]
      rq = DabinFurniture.rounds(o)                                # 끝 라운드면 EP 자리 폭이 반지름이다
      2.times do
        xa0 = epl ? (rq[0] ? rq[2] : ET) : 0.0; xb0 = w - (epr ? (rq[1] ? rq[2] : ET) : 0.0)
        nn = o[:empty] ? 0 : count(o, xb0 - xa0) + (%w[l r].include?(o[:half].to_s) ? 1 : 0)
        break if nn.zero?
        epl = false if epl && (o[:mods][0] || {})['van'].to_i.positive?
        epr = false if epr && (o[:mods][nn - 1] || {})['van'].to_i.positive?
      end
      # 끝 라운드 (모든 가구 공통 설정): EP 가 있는 끝은 EP 자리에 폭 = 반지름인 둥근 기둥이 선다
      rndl, rndr, rad = DabinFurniture.rounds(o)
      rndl &&= epl; rndr &&= epr
      ewl = rndl ? rad : ET; ewr = rndr ? rad : ET
      x0 = epl ? ewl : 0.0; x1 = w - (epr ? ewr : 0.0)
      df = dd; dc = df - DT - BUMP
      # EP 자리 (모든 가구 공통 설정): 문 앞 = EP 가 문 면까지 나와 정면에서 보인다 / 문 뒤 = EP 가 문 뒤에서 끝나고 문이 EP 앞날을 덮는다
      epb = o.key?(:ep_back) ? o[:ep_back] : (DabinFurniture.respond_to?(:ep_back?) && DabinFurniture.ep_back?)
      epm = epb ? 2.0 - ET : GAP                                   # EP 쪽 문 끝의 여유
      epml = rndl ? GAP : epm; epmr = rndr ? GAP : epm             # 둥근 EP 는 늘 문 앞선까지 나온다 (문이 덮지 않는다)
      if h < 1500.0 then out[:error] = '박스가 낮습니다. 붙박이장은 높이 1500 이상의 박스에 만듭니다.'
      elsif x1 - x0 < 300.0 then out[:error] = '박스가 좁습니다 (가로 300 이상).' + DabinFurniture.round_hint(rndl, rndr, rad)
      elsif dd < 350.0 then out[:error] = '박스가 얕습니다 (깊이 350 이상).'
      end
      return out if out[:error]
      if o[:empty]                                                 # 새로 시작한 빈 상태: 통을 하나씩 넣는다
        out[:error] = "통이 없습니다 — 통 수의 '+'를 눌러 통을 넣으세요 ('자동' = 가로에 맞춰 한 번에 채우기)."
        out[:info] = { n: 0, nf: 0, half: nil, mw: 0.0, mods: [], doors: [], df: df }
        return out
      end
      # 위 몰딩: 무몰딩 = 문이 맨 위까지 / 속몰딩 = 문 뒤에 서고 문 위로 20 보임 / 서라운딩 = 문과 같은 면으로 60 이 다 보임. 통 윗면은 몰딩 밑에서 끝난다
      ml = o[:mould]
      hb = ml == 'none' ? h : h - MH
      dtop = { 'none' => h - 2.0, 'in' => h - 20.0, 'surround' => h - MH - GAP }[ml]
      mcuts = []                                                   # 위 몰딩이 끊기는 자리 (문 앞으로 나온 화장대 옆 EP 가 맨 위까지 올라가 몰딩을 나눈다)
      n = count(o, x1 - x0)
      # 반통: 온통의 절반 폭 · 문 한 짝짜리 통을 왼쪽 끝이나 오른쪽 끝에 하나 더 둔다
      nf = n
      half = %w[l r].include?(o[:half].to_s) ? o[:half].to_s : nil
      unit = (x1 - x0) / (nf + (half ? 0.5 : 0.0))
      ws = Array.new(nf, unit)
      if half                                                      # 반통 자리: 왼쪽 끝 / 오른쪽 끝, 또는 그림에서 끌어다 놓은 자리(hpos)
        hi = half == 'l' ? 0 : nf
        hi = [[o[:hpos].to_i, 0].max, nf].min if o[:hpos] && o[:hpos].to_i >= 0
        ws.insert(hi, unit / 2.0)
      end
      n = ws.size
      pt << (rndl ? ['EP(왼쪽) 라운드', :ep, 0.0, ewl, 0.0, df, 0.0, h, DabinFurniture.round_mark(:l, rad)] : ['EP(왼쪽)', :ep, 0.0, ET, 0.0, (epb ? dc : df), 0.0, h]) if epl
      pt << (rndr ? ['EP(오른쪽) 라운드', :ep, w - ewr, w, 0.0, df, 0.0, h, DabinFurniture.round_mark(:r, rad)] : ['EP(오른쪽)', :ep, w - ET, w, 0.0, (epb ? dc : df), 0.0, h]) if epr
      holes = []                                                   # 좌대가 끊기는 자리 (의자형 노출 화장대: 바닥까지 열린다)
      mods = []; doors = []
      # 통 k 가 '노출 화장대'인가 (문 없이 열린 칸). 옆 통의 문이 이 통의 옆판·옆 EP 앞날까지 덮어야 해서 미리 알아 둔다
      van_at = lambda do |k|                                        # [화장대 종류(0 = 아님), 매립인가] — 통이 좁거나 낮으면 0
        next [0, false] if k.negative? || k >= n
        mm2 = o[:mods][k] || fix(DEF_MOD)
        next [0, false] unless mm2['van'].to_i.positive?
        zz0 = PL + T; zz1 = hb - T
        th2 = (mm2['th'] || TOP_H).to_f
        ztt = mm2['top'] == 1 && zz1 - zz0 > th2 + 600.0 ? zz1 - th2 - T : zz1
        ws[k] - T * 2.0 >= 250.0 && ztt - zz0 >= 1400.0 ? [mm2['van'].to_i, mm2['vin'].to_i == 1] : [0, false]
      end
      vex_at = lambda { |k| v = van_at.call(k); v[0].positive? && !v[1] }
      n.times do |k|
        m = o[:mods][k] || fix(DEF_MOD)
        mw = ws[k]
        xa = x0 + ws[0, k].sum; xb = xa + mw
        ia = xa + T; ib = xb - T
        ml = k.zero? && epl ? epml : GAP / 2.0                 # 문 좌우 여유: EP 쪽은 틈 4, 통과 통 사이는 2 + 2
        mr = k == n - 1 && epr ? epmr : GAP / 2.0
        # 문·앞판의 좌우 끝. 옆 통이 노출 화장대면 이 통의 문이 그쪽 옆판과 옆 EP 앞날까지 덮는다 (EP 는 문 뒤에 숨는다).
        # 이 통이 노출 화장대면, 문 달린 옆 통이 있는 쪽은 열린 칸 안쪽 선에서 끝난다
        me_vex = vex_at.call(k)
        cov_l = me_vex && k.positive? && !vex_at.call(k - 1)
        cov_r = me_vex && k < n - 1 && !vex_at.call(k + 1)
        dl = xa + ml; dr = xb - mr
        # 화장대 통은 EP 를 따로 덧대지 않고 통 옆판 자체가 EP(겉 색)다.
        #   EP 문 뒤: 옆 통의 문이 이 옆판 앞날을 덮는다 / EP 문 앞: 옆판이 문 면까지 나와 정면에서 보이고, 문·앞판은 옆판 사이에 들어간다
        dl -= T if !me_vex && vex_at.call(k - 1) && epb
        dr += T if !me_vex && vex_at.call(k + 1) && epb
        dl = xa + T + GAP / 2.0 if cov_l || (me_vex && !epb)
        dr = xb - T - GAP / 2.0 if cov_r || (me_vex && !epb)
        tag = "#{k + 1}통#{mw < unit - 1.0 ? '(반통)' : ''}"
        z0 = PL + T; z1 = hb - T
        vk = van_at.call(k)
        sk = vk[0].positive? ? :face : :body                        # 화장대 통: 통 옆판 자체를 겉 색(EP)으로 (판이 겹겹이 안 생기고, 옆판에 경첩이 그대로 달린다)
        efr = me_vex && !epb                                        # 노출 + EP 문 앞: 옆판이 문 면까지 나와 정면에서 보인다
        if vk[0].positive?
          # 화장대 통의 옆판 = EP 한 장. 바닥까지 내려온다 (그 밑의 좌대는 뺀다). EP 문 앞이면 뒤에서 문 면까지 · 맨 위까지 온전한 판
          pt << ["#{tag} 옆판(왼쪽)", :face, xa, ia, 0.0, (efr ? df : dc), 0.0, (efr ? h : hb)]
          pt << ["#{tag} 옆판(오른쪽)", :face, ib, xb, 0.0, (efr ? df : dc), 0.0, (efr ? h : hb)]
          holes << [xa, ia] << [ib, xb]
          mcuts << [xa, ia] << [ib, xb] if efr                      # 위 몰딩은 앞으로 나온 옆판에서 끊긴다
        else
          pt << ["#{tag} 옆판(왼쪽)", sk, xa, ia, 0.0, dc, PL, hb]
          pt << ["#{tag} 옆판(오른쪽)", sk, ib, xb, 0.0, dc, PL, hb]
        end
        vch = vk[0] == 2                                           # 의자형 화장대: 앞쪽 300 은 바닥까지 비운다 (밑판·좌대 없음)
        pt << ["#{tag} 밑판", :body, ia, ib, 0.0, (vch ? (vk[1] ? dc - 25.0 : df) - 300.0 - DT : dc), PL, z0]
        pt << ["#{tag} 윗판", :body, ia, ib, 0.0, dc, z1, hb]
        pt << ["#{tag} 뒷판", :back, ia, ib, 0.0, BACK, z0, z1]
        zt = z1                                                   # 가운데 칸의 위
        tph = (m['th'] || TOP_H).to_f                             # 상단 칸 높이 (통마다)
        if m['top'] == 1 && z1 - z0 > tph + 600.0
          pt << ["#{tag} 상단 칸 선반", :body, ia, ib, BACK, dc - 20.0, z1 - tph - T, z1 - tph]
          zt = z1 - tph - T
        end
        # 화장대: 서랍형(아래가 서랍 3단) / 의자형(아래가 들어가 의자를 넣는다). 노출 = 문 없이 보임 / 매립 = 문 안에 들어감
        van = m['van'].to_i; vin = m['vin'].to_i == 1
        if van.positive? && (ib - ia < 250.0 || zt - z0 < 1400.0)        # 반통에도 들어가게 안쪽 폭 250 부터
          out[:notes] << "#{tag}: 통이 너무 좁거나(안쪽 폭 250 미만) 낮아서 화장대를 넣지 못했습니다."
          van = 0
        end
        vex = van.positive? && !vin
        vinfo = nil
        if van.positive?
          ch = m['vh'].to_f >= 650.0 ? m['vh'].to_f : (van == 1 ? 800.0 : 750.0)      # 상판 윗면 높이
          ct = 20.0                                                 # 상판 두께
          # 매립 = 노출과 똑같은 화장대 앞에 문만 달린 것. 그래서 앞판·상판이 문 두께만큼 뒤(통 앞선)에서 끝난다
          vf = vin ? dc - 25.0 : df                                 # 화장대 앞면 (매립은 손잡이가 문에 안 닿게 25 더 들어간다)
          fd1 = vf; fd0 = vf - DT
          la = ia; lb = ib                                          # 열린 칸의 안쪽 폭 (노출은 양옆 EP 안쪽, 매립은 통 옆판 안쪽)
          sdn = mw > 600.0 ? 2 : 1                                  # 아래 수납 문·상판 서랍의 짝 수 (좁은 통은 1)
          fronts = []; knee = nil; lowd = []
          # 서랍 앞판 뒤의 서랍 통 (옆 2 · 바닥 · 뒤)
          vbox = lambda do |nm, xl, xr, zl2, zh2, fz = nil|
            next if zh2 - zl2 < 40.0 || xr - xl < 120.0
            if fz && Closet.rail_ok?(xl - 5.0, xr + 5.0, [fz[2], z0 - 20.0].max, fz[3], fd1)      # 맨 아래 서랍은 통 밑판 위에 놓이게
              (out[:drawers] ||= []) << { name: nm, a: xl - 5.0, b: xr + 5.0, z0: fz[2], z1: fz[3], base: [fz[2], z0].max, low: false, inner: false, df: fd1 }
              next
            end
            pt << ["#{nm} 통 옆(왼쪽)", :drw, xl, xl + 12.0, BACK + 20.0, fd0, zl2, zh2]
            pt << ["#{nm} 통 옆(오른쪽)", :drw, xr - 12.0, xr, BACK + 20.0, fd0, zl2, zh2]
            pt << ["#{nm} 통 바닥", :drw, xl + 12.0, xr - 12.0, BACK + 20.0, fd0, zl2, zl2 + 12.0]
            pt << ["#{nm} 통 뒤", :drw, xl + 12.0, xr - 12.0, BACK + 20.0, BACK + 32.0, zl2 + 12.0, zh2]
          end
          # 화장대의 상단 칸: 문 뒤에 네 면 목대(테두리)를 두고 — 경첩과 푸시 장치를 달 자리 — 가운데에 선반을 하나 넣는다
          if zt < z1 && z1 - (zt + T) > 160.0 && ib - ia > 160.0
            ra = zt + T; rb = z1; rw = 40.0
            pt << ["#{tag} 상단 칸 목대(왼쪽)", :body, ia, ia + rw, dc - T, dc, ra, rb]
            pt << ["#{tag} 상단 칸 목대(오른쪽)", :body, ib - rw, ib, dc - T, dc, ra, rb]
            pt << ["#{tag} 상단 칸 목대(위)", :body, ia + rw, ib - rw, dc - T, dc, rb - rw, rb]
            pt << ["#{tag} 상단 칸 목대(아래)", :body, ia + rw, ib - rw, dc - T, dc, ra, ra + rw]
            if rb - ra > 300.0
              sm = (ra + rb) / 2.0
              pt << ["#{tag} 상단 칸 가운데 선반", :body, ia, ib, BACK, dc - 20.0, sm - T / 2.0, sm + T / 2.0]
            end
          end
          # 열린 칸의 천장 · 뒷면은 EP(겉 색), 양옆은 통 옆판(겉 색)
          pt << ["#{tag} 화장대 천장 EP", :face, la, lb, BACK, dc, zt - ET, zt]
          if vin
            fa = la + 2.0; fb = lb - 2.0; fg = GAP
            pt << ["#{tag} 화장대 상판", :face, la, lb, BACK, vf, ch - ct, ch]
          else
            fa = dl; fb = dr; fg = GAP
            if fa >= ia                                              # 앞판이 옆판 사이에 들어갈 때: 상판은 네모 한 장
              pt << ["#{tag} 화장대 상판", :face, ia, ib, BACK, df, ch - ct, ch]
            else                                                     # 앞판이 옆판 앞날을 덮을 때: 상판 앞코도 같이 넓어진다 (한 덩어리)
              out[:slabs] << ["#{tag} 화장대 상판", :face, [[ia, BACK], [ib, BACK], [ib, dc + 1.0], [[fb, ib].max, dc + 1.0], [[fb, ib].max, df], [[fa, ia].min, df], [[fa, ia].min, dc + 1.0], [ia, dc + 1.0]].each_with_object([]) { |q, a2| a2 << q unless a2.last == q }, ch - ct, ch]
            end
          end
          bx0 = [fa, ia].max + 4.0; bx1 = [fb, ib].min - 4.0
          if van == 1
            zlo = vin ? z0 + GAP : PL_SHOW
            a1 = ch - ct - fg
            vn = m['vn'].to_i.between?(2, 4) ? m['vn'].to_i : 3     # 서랍 단 수
            fh = (a1 - zlo - fg * (vn - 1)) / vn
            vn.times do |q|
              a = zlo + (fh + fg) * q
              pt << ["#{tag} 화장대 서랍 #{q + 1}", :face, fa, fb, fd0, fd1, a, a + fh]
              fronts << [fa, fb, a, a + fh]
              shd = SHAPES[o[:handle]] || SHAPES['ikea']             # 서랍 손잡이: 고른 플랩 손잡이를 앞판 윗날 가운데에 가로로 (매립도 같다)
              (o[:handle] == 'none' ? [] : out[:plates]) << { name: "#{tag} 화장대 서랍 #{q + 1} #{shd[:name]}", top: true, xc: (ia + ib) / 2.0, zt: a + fh, df: vf, len: [shd[:len], ib - ia - 80.0].min, shape: shd }
              vbox.call("#{tag} 화장대 서랍 #{q + 1}", bx0, bx1, [a + 12.0, z0 + 4.0].max, a + fh - 36.0, fronts.last)
            end
          else
            # 의자형: 상판 밑 서랍은 받침판보다 20 길게 내려와 밑에서 손을 넣어 연다 (손잡이 없음). 그 아래는 바닥까지 비고, 양옆 EP 가 바닥까지 내려간다
            a1 = ch - ct - GAP; a0 = a1 - 120.0; zu = a0 + 20.0     # zu = 서랍 받침판 밑면 (의자 자리의 천장)
            aw = (fb - fa - GAP * (sdn - 1)) / sdn                  # 상판 서랍은 아래 수납 문과 같은 짝 수로 나눠 선을 맞춘다
            sdn.times do |q|
              ax = fa + (aw + GAP) * q
              pt << ["#{tag} 화장대 상판 서랍#{sdn > 1 ? " #{q + 1}" : ''}", :face, ax, ax + aw, fd0, fd1, a0, a1]
              fronts << [ax, ax + aw, a0, a1]
            end
            pt << ["#{tag} 화장대 서랍 받침판", :face, ia, ib, BACK, fd0, zu, zu + T]
            bw = (bx1 - bx0 - 8.0 * (sdn - 1)) / sdn
            sdn.times { |q| vbox.call("#{tag} 화장대 상판 서랍#{sdn > 1 ? " #{q + 1}" : ''}", bx0 + (bw + 8.0) * q, bx0 + (bw + 8.0) * q + bw, zu + T + 2.0, a1 - 8.0) }
            rd1 = vf - 300.0                                         # 의자 자리 뒤로 300 들어간 수납 (문 2짝)
            pt << ["#{tag} 화장대 아래 수납 좌대", :kick, ia, ib, 0.0, rd1 - DT, 0.0, PL]
            holes << [ia, ib]
            hw = (lb - la - GAP * (sdn + 1)) / sdn
            sdn.times do |q|
              a = la + GAP + (hw + GAP) * q
              pt << ["#{tag} 화장대 아래 수납 문 #{q + 1}", :face, a, a + hw, rd1 - DT, rd1, PL_SHOW, zu - GAP]
              lowd << [a, a + hw, PL_SHOW, zu - GAP]
              # 경첩: 한 짝이면 왼쪽 옆판에, 두 짝이면 바깥쪽 옆판에 하나씩 (가운데서 마주 열린다)
              hl2 = !(sdn == 2 && q == 1)
              Closet.hinge_zs(out, (hl2 ? ia : ib), (hl2 ? 1 : -1), rd1 - DT, PL_SHOW, zu - GAP).each do |hz|
                (out[:hinges] ||= []) << { x: (hl2 ? ia : ib), sg: (hl2 ? 1 : -1), z: hz, d: rd1 - DT, door: "#{tag} 화장대 아래 수납 문 #{q + 1}", px: (hl2 ? a + 7.5 : a + hw - 7.5), py: rd1 - DT + 10.5, mxa: 90.0 }
              end
            end
            knee = [la, lb, 0.0, zu]
          end
          # 거울장: 깊이 150, 거울 문은 몸통보다 25 길게 내려와 밑에서 손을 넣어 연다. 거울 한 짝마다 얇은 스텐 프레임 한 덩어리
          mz0 = ch + m['vg'].to_f; mz1 = zt - ET; nm = m['vm'].to_i.between?(1, 3) ? m['vm'].to_i : (lb - la > 860.0 ? 3 : (lb - la > 500.0 ? 2 : 1)); md0 = BACK + 132.0; md1 = BACK + 150.0; mxa = la; mxb = lb
          # 거울장은 속이 빈 수납장이다: 바닥 · 천장 · 뒤 + 선반 (양옆은 통 옆판이 그대로 옆이 된다). 거울 문은 경첩으로 열린다 (세 짝이면 둘째·셋째 문 사이에 칸막이를 세워 둘째 문을 거기에 단다)
          pt << ["#{tag} 화장대 거울장 바닥", :face, la, lb, BACK, md0, mz0, mz0 + T]
          pt << ["#{tag} 화장대 거울장 천장", :face, la, lb, BACK, md0, mz1 - T, mz1]
          pt << ["#{tag} 화장대 거울장 뒤", :face, la, lb, BACK, BACK + 9.0, mz0 + T, mz1 - T]
          mdiv = nm == 3 ? mxa + ((mxb - mxa - 3.0 * 2) / 3.0 + 3.0) * 2 - 1.5 : nil      # 칸막이 가운데 (둘째·셋째 문 사이 틈의 한가운데)
          pt << ["#{tag} 화장대 거울장 칸막이", :face, mdiv - T / 2.0, mdiv + T / 2.0, BACK + 9.0, md0, mz0 + T, mz1 - T] if mdiv
          mih = mz1 - mz0 - 2 * T
          msn = mih > 700.0 ? 2 : (mih > 350.0 ? 1 : 0)
          msn.times do |si|
            sz = mz0 + T + mih * (si + 1) / (msn + 1.0)
            (mdiv ? [[la, mdiv - T / 2.0], [mdiv + T / 2.0, lb]] : [[la, lb]]).each_with_index do |(sa, sb), sj|
              pt << ["#{tag} 화장대 거울장 선반 #{si + 1}#{mdiv ? "-#{sj + 1}" : ''}", :body, sa, sb, BACK + 9.0, md0 - 12.0, sz - T / 2.0, sz + T / 2.0]
            end
          end
          pt << ["#{tag} 화장대 뒷면 EP", :face, la, lb, BACK, BACK + 9.0, ch, mz0]
          mwid = (mxb - mxa - 3.0 * (nm - 1)) / nm
          fw = 4.0                                                   # 스텐 프레임 폭
          ma = mz0 - 25.0; mb = mz1 - 2.0
          nm.times do |q|
            a = mxa + (mwid + 3.0) * q; b = a + mwid
            pt << ["#{tag} 화장대 거울 #{q + 1}", :mirror, a + fw, b - fw, md0, md1 - 1.0, ma + fw, mb - fw]
            out[:rings] << ["#{tag} 화장대 거울 #{q + 1} 프레임", :sus, a, b, ma, mb, fw, md0, md1]
            # 거울 문의 경첩: 첫 문은 왼쪽 옆, 마지막 문은 오른쪽 옆, 세 짝의 가운데 문은 칸막이에 (프레임은 이름이 '거울 n 프레임'이라 문과 함께 돈다)
            mhl = q.zero?
            mhx = mhl ? la : (mdiv && q == 1 ? mdiv - T / 2.0 : lb)
            Closet.hinge_zs(out, mhx, (mhl ? 1 : -1), md0, ma, mb).each do |hz|
              (out[:hinges] ||= []) << { x: mhx, sg: (mhl ? 1 : -1), z: hz, d: md0, door: "#{tag} 화장대 거울 #{q + 1}", px: (mhl ? a + 7.5 : b - 7.5), py: md1 - DT + 10.5, mxa: 90.0 }
            end
          end
          rods = []; nd = 0; ns = 0; xds = []; sp = 0; low = 0.0; fit = false; cells = []
          dz0 = vin ? PL_SHOW : zt - 20.0
          vinfo = { kind: van, in: vin, ch: ch, x: [ia, ib], fronts: fronts.map { |q| q.map { |v| v.round(1) } }, knee: knee && knee.map { |v| v.round(1) }, lowd: lowd.map { |q| q.map { |v| v.round(1) } },
                    mirror: [mxa, mxb, ma, mb].map { |v| v.round(1) }, nm: nm }
        else
        # 노출 서랍: 문 밑에 밖으로 보이는 서랍 (통 폭 그대로). 문은 그 위에서 시작하고, 안쪽은 서랍 위에 칸막이 판을 깔고 그 위부터 쓴다
        xd = [m['xd'].to_i, ((zt - z0 - 700.0) / (XD_H + GAP)).floor].min
        xd = 0 if xd < 0
        dz0 = PL_SHOW + (XD_H + GAP) * xd                         # 문 아랫선
        xds = []
        xd.times do |q|
          a = PL_SHOW + (XD_H + GAP) * q; b = a + XD_H
          pt << ["#{tag} 노출 서랍 #{q + 1}", :door, dl, dr, df - DT, df, a, b]
          if Closet.rail_ok?(ia, ib, [a, z0].max, b, df)             # 서랍통 · 언더레일 (하부장 서랍과 같은 것) → 문 열기 버튼으로 빠진다
            (out[:drawers] ||= []) << { name: "#{tag} 노출 서랍 #{q + 1}", a: ia, b: ib, z0: a, z1: b, base: [a, z0].max, low: false, inner: false, df: df }
          end
          xds << [a, b]
          # 서랍 손잡이: 고른 플랩 손잡이를 서랍 앞판 윗날 가운데에 가로로 단다
          shd = SHAPES[o[:handle]] || SHAPES['ikea']
          (o[:handle] == 'none' ? [] : out[:plates]) << { name: "#{tag} 노출 서랍 #{q + 1} #{shd[:name]}", top: true, xc: (xa + xb) / 2.0, zt: b, df: df, len: [shd[:len], mw - 80.0].min, shape: shd }
        end
        zf = z0                                                   # 안쪽을 쓰기 시작하는 높이
        if xd.positive?
          pt << ["#{tag} 노출 서랍 윗판", :body, ia, ib, BACK, dc, dz0 - 8.0 - T, dz0 - 8.0]
          zf = dz0 - 8.0
        end
        # 칸 하나(가로 ca~cb, 높이 za~zt2)를 채운다: 밑에서부터 속서랍, 위에 옷봉, 그 사이에 선반. edge = [왼쪽이 통 옆판인가, 오른쪽이 통 옆판인가]
        fill = lambda do |tg, c, ca, cb, za, zt2, edge|
          zb = za
          room = c['rod'].to_i >= 1 ? 500.0 : 0.0                  # 옷봉이 있으면 그 밑에 옷 걸 자리는 남긴다
          nd = [c['dr'].to_i, ((zt2 - za - room) / (DR_H + GAP)).floor].min
          nd = 0 if nd < 0
          if nd.positive?
            hh = (DR_H + GAP) * nd
            sl = edge[0] ? SP : 0.0; sr = edge[1] ? SP : 0.0       # 목대는 경첩이 달리는 통 옆판 쪽에만
            pt << ["#{tg} 속서랍 목대(왼쪽)", :body, ca, ca + sl, BACK, dc - DR_BACK, za, za + hh] if sl.positive?
            pt << ["#{tg} 속서랍 목대(오른쪽)", :body, cb - sr, cb, BACK, dc - DR_BACK, za, za + hh] if sr.positive?
            fa = ca + sl + 2.0; fb = cb - sr - 2.0; fc = (fa + fb) / 2.0
            nd.times do |q|
              a = za + (DR_H + GAP) * q + GAP; b = a + DR_H - GAP
              nw = [[(fb - fa) * 0.22, 90.0].max, 140.0].min / 2.0      # 손 넣는 따냄 (가운데 위)
              out[:polys] << ["#{tg} 속서랍 #{q + 1} 앞판", :body, [[fa, a], [fb, a], [fb, b], [fc + nw, b], [fc + nw - 14.0, b - 28.0], [fc - nw + 14.0, b - 28.0], [fc - nw, b], [fa, b]], dc - DR_BACK - 16.0, dc - DR_BACK, [a, b]]
              # 서랍통 · 블룸 언더레일은 하부장 서랍과 같은 것을 넣는다 (문 열기 버튼으로 앞판을 누르면 레일을 따라 빠진다)
              (out[:drawers] ||= []) << { name: "#{tg} 속서랍 #{q + 1} 앞판", a: fa - 2.0, b: fb + 2.0, z0: a, z1: b, base: a - 16.0, low: false, inner: false }
              out[:drawer_df] = dc - DR_BACK - 16.0 + DT          # 서랍통 앞 = 속서랍 앞판 뒷면
            end
            if zt2 - (za + hh) > T + 30.0
              pt << ["#{tg} 속서랍 윗판", :body, ca, cb, BACK, dc - 20.0, za + hh, za + hh + T]
              zb = za + hh + T
            else
              zb = za + hh
            end
          end
          rod = c['rod'].to_i; ns = c['sh'].to_i; rz = []
          sa = zb; sb = zt2; top_at = false                        # 선반이 들어갈 구간
          if rod >= 1 && zt2 - zb > 300.0
            zr = zt2 - 60.0
            rz << zr
            if rod == 2 && zt2 - zb > 1500.0
              rz << zb + (zt2 - zb) / 2.0 - 60.0
              ns = 0
            else
              sb = zr - HANG; top_at = true
            end
          end
          ns = 0 if ns.positive? && sb - sa < 180.0
          ns = [ns, ((sb - sa) / 150.0).floor].min if ns.positive?
          ns.times do |q|
            zz = top_at ? sa + (sb - sa) * (q + 1) / ns.to_f : sa + (sb - sa) * (q + 1) / (ns + 1.0)
            pt << ["#{tg} 선반 #{q + 1}", :body, ca, cb, BACK, dc - 20.0, zz - T, zz]
          end
          rc = (BACK + dc) / 2.0
          rz.each_with_index { |zr, q| out[:rods] << { name: "#{tg} 옷봉 #{q + 1}", x0: ca, x1: cb, d: rc, z: zr } }
          [rz, nd, ns]
        end
        # 통 안을 나눈다: 안 나눔 / 아래만 좌우로(위는 통짜) / 세로로 길게 좌우로
        sp = m['split'].to_i
        mid = (ia + ib) / 2.0; hf = T / 2.0
        low = m['low'].to_f
        # 아래만 나눌 때 속서랍이 있으면(옷봉 없는 칸) 가로 칸막이를 서랍 바로 위에 맞춘다 → 서랍 위에 빈 틈이 안 남는다
        stack = sp == 1 ? [m, m['b']].map { |c| c['rod'].to_i >= 1 ? 0 : c['dr'].to_i }.max : 0
        fit = stack.positive?
        low = (DR_H + GAP) * stack + GAP if fit
        cells = []
        if sp == 2 && ib - ia >= 500.0
          pt << ["#{tag} 세로 칸막이", :body, mid - hf, mid + hf, BACK, dc - 20.0, zf, zt]
          rods, nd, ns = fill.call("#{tag} 왼쪽 칸", m, ia, mid - hf, zf, zt, [true, false])
          rb = fill.call("#{tag} 오른쪽 칸", m['b'], mid + hf, ib, zf, zt, [false, true])
          cells = [['a', ia, mid - hf, zf, zt, nd, ns], ['b', mid + hf, ib, zf, zt, rb[1], rb[2]]]
        elsif sp == 1 && ib - ia >= 500.0 && zt - zf >= low + 400.0
          zl = zf + low
          pt << ["#{tag} 가로 칸막이", :body, ia, ib, BACK, dc - 20.0, zl, zl + T]
          pt << ["#{tag} 세로 칸막이", :body, mid - hf, mid + hf, BACK, dc - 20.0, zf, zl]
          rods, nd, ns = fill.call("#{tag} 아래 왼쪽 칸", m, ia, mid - hf, zf, zl, [true, false])
          rb = fill.call("#{tag} 아래 오른쪽 칸", m['b'], mid + hf, ib, zf, zl, [false, true])
          ru = fill.call("#{tag} 위 칸", m['u'].merge('dr' => 0), ia, ib, zl + T, zt, [true, true])
          cells = [['a', ia, mid - hf, zf, zl, nd, ns], ['b', mid + hf, ib, zf, zl, rb[1], rb[2]], ['u', ia, ib, zl + T, zt, 0, ru[2]]]
        else
          sp = 0
          rods, nd, ns = fill.call(tag, m, ia, ib, zf, zt, [true, true])
          cells = [['a', ia, ib, zf, zt, nd, ns]]
        end
        end
        hz_keep = out[:info][:hz]
        # 문: 통 폭이 600 을 넘으면 두 짝 (가운데서 마주 열림), 아니면 한 짝
        dn = mw > 600.0 ? 2 : 1
        dw = (dr - dl - GAP * (dn - 1)) / dn
        (vex && zt >= z1 ? 0 : dn).times do |q|          # 노출 화장대는 상단 칸에만 문이 달린다 (상단 칸이 없으면 문 없음)
          a = dl + (dw + GAP) * q; b = a + dw
          left = (dn == 2 && q == 1) || (dn == 1 && (xa + xb) / 2.0 > (x0 + x1) / 2.0)      # 한 짝 문의 손잡이는 장 가운데 쪽 날에 (손잡이가 한쪽으로 모이게)
          e = left ? a : b; sg = left ? 1.0 : -1.0
          doors << [a, b, dz0, dtop, e, sg, !(dn == 2 && q.zero?) && !vex && o[:handle] != 'none']
          # 경첩 (블룸 110° · 상부장과 같은 것): 손잡이 반대쪽 통 옆판에 단다. 화장대 통의 문(상단 칸 문 · 매립 문)에도 단다.
          #   110° 까지 열리는 것은 경첩 쪽이 장의 트인 끝(EP 없음)일 때뿐, 나머지는 90°
          if true
            hleft = !left
            free = van.zero? && (hleft ? (k.zero? && !epl) : (k == n - 1 && !epr))
            Closet.hinge_zs(out, (hleft ? ia : ib), (hleft ? 1 : -1), dc, dz0, dtop).each do |hz|
              (out[:hinges] ||= []) << { x: (hleft ? ia : ib), sg: (hleft ? 1 : -1), z: hz, d: dc, door: "#{tag} 문 #{q + 1}", px: (hleft ? a + 7.5 : b - 7.5), py: df - DT + 10.5, mxa: (free ? 110.0 : 90.0) }
            end
          end
          if o[:handle] == 'bar'
            # 테라칸 장농·붙박이장 1M 알루미늄 손잡이 (손잡이1번가 제품 사진 기준): 문 앞면, 여는 쪽 끝에 세로로 붙는 길이 1000 · 폭 30 프로파일.
            # 문에 닿는 좁은 발 위에 비스듬히 들린 넓은 날개가 얹힌 단면이고, 날개 밑으로 손가락을 걸어 당긴다. 두 짝이면 두 문에 마주 보게 하나씩
            pt << ["#{tag} 문 #{q + 1}", :door, a, b, df - DT, df, dz0, dtop]
            hl = [1000.0, dtop - dz0 - 200.0].min
            hc = [[1000.0, dz0 + hl / 2.0 + 80.0].max, dtop - hl / 2.0 - 80.0].min
            out[:lofts] << { name: "#{tag} 문 #{q + 1} 테라칸 알루미늄 손잡이 1M", e: e, sg: sg, df: df, z0: hc - hl / 2.0, z1: hc + hl / 2.0 }
            out[:info][:hz] = [hc - hl / 2.0, hc + hl / 2.0]
          else
            pt << ["#{tag} 문 #{q + 1}", :door, a, b, df - DT, df, dz0, dtop]
            if o[:handle] == 'long'
              # 모데나 롱 가구손잡이 1000 (철물로 제품 사진 기준): 문 앞면, 여는 쪽 끝에 세로로 붙는 납작한 긴 막대 (폭 20 · 두께 10 · 끝 둥글게).
              # 문 틈 쪽 옆구리가 위쪽 480 구간에서 절반(10)만큼 비스듬히 파여 있어 거기로 손가락을 걸어 당긴다. 문 아래 끝에서 15 위부터 시작
              hl = [1000.0, dtop - dz0 - 200.0].min
              hz0 = dz0 + 15.0
              hk = hl / 1000.0
              arc = lambda { |cu, cv, a0| (0..8).map { |i| an = (a0 + 11.25 * i) * Math::PI / 180.0; [cu + 6.0 * Math.cos(an), cv + 6.0 * Math.sin(an)] } }
              uv = arc.call(14.0, 6.0, -90.0) + arc.call(14.0, hl - 6.0, 0.0) + arc.call(6.0, hl - 6.0, 90.0)       # 아래 오른쪽 → 위 오른쪽 → 위 왼쪽 모서리 (둥글게)
              v1 = 920.0 * hk; v0 = 440.0 * hk                                                                         # 문 틈 쪽 옆구리의 파인 자리 (들어가고 나오는 곳도 둥글게)
              uv += (0..6).map { |i| t = Math::PI / 2.0 * i / 6.0; [10.0 - 10.0 * Math.cos(t), v1 + 10.0 - 10.0 * Math.sin(t)] }
              uv += (0..6).map { |i| t = Math::PI / 2.0 * i / 6.0; [10.0 - 10.0 * Math.sin(t), v0 - 10.0 + 10.0 * Math.cos(t)] }
              uv += arc.call(6.0, 6.0, 180.0)[0..-2]                                                                    # 아래 왼쪽 모서리
              out[:polys] << ["#{tag} 문 #{q + 1} #{SHAPES['long'][:name]}", :hwhite, uv.map { |u, v| [e + sg * u, hz0 + v] }, df, df + 10.0, [hz0, hz0 + hl]]
              out[:info][:hz] = [hz0, hz0 + hl]
              next
            end
            next if vex                                     # 노출 화장대의 상단 칸 문은 손잡이 없이 밑에서 연다
            next if o[:handle] == 'none'                    # 손잡이 없음을 고르면 문·서랍에 손잡이를 달지 않는다
            next if dn == 2 && q.zero?                      # 두 짝이면 손잡이는 오른쪽 문에만 단다 (왼쪽 문은 민짜)
            sh = SHAPES[o[:handle]] || SHAPES['ikea']
            hl = [sh[:len], dtop - dz0 - 200.0].min
            hz = [[1000.0, dz0 + hl / 2.0 + 60.0].max, dtop - hl / 2.0 - 60.0].min
            out[:plates] << { name: "#{tag} 문 #{q + 1} #{sh[:name]}", e: e, sg: sg, df: df, z0: hz - hl / 2.0, z1: hz + hl / 2.0, shape: sh }
            out[:info][:hz] = [hz - hl / 2.0, hz + hl / 2.0]
          end
        end
        out[:info][:hz] = hz_keep if vex                         # 상단 칸 문의 손잡이 높이가 다른 통 그림에 섞이지 않게
        mods << { van: vinfo, x: [xa, xb], top: (zt < z1 ? [zt + T, z1] : nil), rods: rods, nd: nd, ns: ns, xd: xds, dn: dn, dw: dw.round(1), split: sp, low: low.round, fit: (sp == 1 && fit), cells: cells.map { |c| [c[0]] + c[1, 4].map { |q| q.round(1) } + c[5, 2] } }
      end
      if o[:mould] != 'none'
        inm = o[:mould] == 'in'
        mnm = inm ? '속몰딩' : '서라운딩 몰딩'
        md0, md1 = inm ? [df - DT - 18.0, df - DT] : [df - DT, df]
        mx0 = !inm && epb && !rndl ? 0.0 : x0; mx1 = !inm && epb && !rndr ? w : x1      # (둥근 EP 는 맨 위까지 올라가고, 몰딩은 그 안쪽에서 끝난다)
        cur = mx0; q = 0
        mcuts.sort.each do |ca, cb|
          if ca - cur > 1.0
            pt << [q.zero? ? mnm : "#{mnm} #{q + 1}", :mould, cur, ca, md0, md1, h - MH, h]
            pt << [q.zero? ? '윗면 막음' : "윗면 막음 #{q + 1}", :body, cur, ca, 0.0, md0, h - T, h]   # 윗면 막음: 몰딩이 있어도 장 위가 비어 보이지 않게 맨 위를 판으로 덮는다 (모든 가구 윗면 통일)
            q += 1
          end
          cur = cb
        end
        pt << [q.zero? ? mnm : "#{mnm} #{q + 1}", :mould, cur, mx1, md0, md1, h - MH, h] if mx1 - cur > 1.0
        pt << [q.zero? ? '윗면 막음' : "윗면 막음 #{q + 1}", :body, cur, mx1, 0.0, md0, h - T, h] if mx1 - cur > 1.0
      end
      cur = x0
      holes.sort.each_with_index do |(ha, hb2), q|
        pt << ["좌대#{q.zero? ? '' : " #{q + 1}"}", :kick, cur, ha, 0.0, df - PL_IN, 0.0, PL] if ha - cur > 1.0
        cur = hb2
      end
      pt << ["좌대#{holes.empty? ? '' : " #{holes.size + 1}"}", :kick, cur, x1, 0.0, df - PL_IN, 0.0, PL] if x1 - cur > 1.0
      out[:info] = { n: n, nf: nf, half: half, mw: unit.round(1), mods: mods, doors: doors, df: df, hz: out[:info][:hz] }
      out[:notes] << "온통 #{nf}개#{half ? " + 반통 1개 (#{half == 'l' ? '왼쪽' : '오른쪽'} 끝 · 폭 #{(unit / 2.0).round} · 문 1짝)" : ''} · 온통 폭 #{unit.round} · 문 한 짝 #{mods[half == 'l' ? [1, n - 1].min : 0][:dw].round}."
      out[:notes] << "#{MOULDS[o[:mould]]}#{o[:mould] == 'in' ? ' (문 위로 20 보임)' : (o[:mould] == 'surround' ? ' (위 60, 문과 같은 면)' : '')} · 문 틈 #{GAP.round} · 좌대는 문 밑으로 #{PL_SHOW.round} 보임 (좌대 높이 #{PL.round})."
      out[:notes] << "상단 칸 높이 #{TOP_H.round} · 속서랍 한 단 #{DR_H.round} · 옷봉 아래 #{HANG.round} 비움."
      out[:notes] << (o[:handle] == 'none' ? '손잡이 없음.' : o[:handle] == 'bar' ? "손잡이: 테라칸 알루미늄 1M (헤어라인 실버 · 폭 30 · 문 앞면 여는 쪽 끝 · 높이 #{(out[:info][:hz] || []).map(&:round).join('~')})." : "손잡이: #{(SHAPES[o[:handle]] || SHAPES['ikea'])[:name]} · 문 옆날 · 높이 #{(out[:info][:hz] || []).map(&:round).join('~')}.")
      out
    end

    # 문 하나의 경첩 높이들. 경첩이 달리는 옆판 앞쪽(앞끝에서 72 · 옆판에서 21)에 걸리는 판(밑판 · 윗판 · 선반 · 칸막이)을 피해서 잡는다.
    #   속서랍 목대는 경첩을 피하라고 덧대는 판이라 걸림으로 치지 않는다
    def self.hinge_zs(out, px, sg, dc, dz0, dtop)
      xr = sg.positive? ? [px + 0.5, px + 21.0] : [px - 21.0, px - 0.5]
      dr = [dc - 72.0, dc - 0.5]
      obs = []
      out[:parts].each do |q|
        next if q[0].to_s.include?('목대')
        obs << [q[6], q[7]] if q[2] < xr[1] && q[3] > xr[0] && q[4] < dr[1] && q[5] > dr[0]
      end
      (out[:polys] || []).each do |_nm, _kind, pts, d0, d1, zr|
        next unless zr.is_a?(Array) && d0 < dr[1] && d1 > dr[0]
        xs = pts.map(&:first)
        obs << zr if xs.min < xr[1] && xs.max > xr[0]
      end
      dh = dtop - dz0
      n = dh <= 900.0 ? 2 : (dh <= 1600.0 ? 3 : (dh <= 2000.0 ? 4 : 5))
      lo = dz0 + 100.0; hi = dtop - 100.0
      return [] if hi - lo < 100.0
      got = []
      n.times do |i|
        z = lo + (hi - lo) * i / (n - 1.0)
        c = (0..50).flat_map { |t| t.zero? ? [z] : [z - 5.0 * t, z + 5.0 * t] }.find do |v|
          v >= dz0 + 45.0 && v <= dtop - 45.0 && obs.none? { |za, zb| za < v + 32.0 && zb > v - 32.0 } && got.none? { |g| (g - v).abs < 70.0 }
        end
        got << c if c
      end
      got.sort
    end

    module Build
      def self.mat(model, kind)
        return Lower::Build.mat2(model, '다빈_가구_손잡이 (알루미늄) Steel', [196, 198, 202]) if kind == :metal
        return Lower::Build.mat2(model, '다빈_가구_모데나 긴 손잡이 (화이트)', [246, 246, 244]) if kind == :hwhite
        return Lower::Build.mat2(model, '다빈_가구_속서랍 통', [236, 236, 232]) if kind == :drw
        return inner(model) if %i[body back].include?(kind)
        return mirror(model) if kind == :mirror
        return Lower::Build.mat2(model, '다빈_가구_거울 프레임 (스텐) Steel', [186, 189, 194]) if kind == :sus
        Lower::Build.mat(model, kind == :mould ? :door : kind)
      end

      # 거울: 소스 보관함 '슬라이드장'의 거울 재질([Mirror 02]1)과 같은 것. 모델에 이미 있으면 그것을 쓰고, 없으면 루비 폴더의 무늬로 만든다
      def self.mirror(model)
        name = '[Mirror 02]1'
        m = model.materials[name]
        return m if m
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(230, 230, 230)
        f = File.join(File.dirname(__FILE__), 'tex', 'mirror_02.jpg')
        if File.exist?(f)
          m.texture = f
          m.texture.size = [3048.0 * MM, 3048.0 * MM]
        end
        m
      rescue StandardError => er
        DabinFurniture.log("거울 재질 오류: #{er.class}: #{er.message}")
        m
      end

      # 위에서 본 모양(pts = [[x, d], ...])을 높이 z0~z1 로 세운 부재 (화장대 상판)
      def self.slab(ents, name, m, pts, z0, z1)
        g = ents.add_group
        f = g.entities.add_face(pts.map { |x, d| Geom::Point3d.new(x * MM, -d * MM, z0 * MM) })
        f.reverse! if f.normal.z < 0
        f.pushpull((z1 - z0) * MM)
        g.material = m
        g.name = name
        g
      rescue StandardError => er
        DabinFurniture.log("붙박이장 부재 오류(#{name}): #{er.class}: #{er.message}")
        nil
      end

      # 앞에서 본 네모 테두리(폭 fw)를 깊이 d0~d1 로 뽑은 한 덩어리 (거울 프레임)
      def self.ring(ents, name, m, x0, x1, z0, z1, fw, d0, d1)
        g = ents.add_group
        y = -d1 * MM
        mk = lambda { |a, b, c, d| [[a, c], [b, c], [b, d], [a, d]].map { |x, z| Geom::Point3d.new(x * MM, y, z * MM) } }
        g.entities.add_face(mk.call(x0, x1, z0, z1))
        hole = g.entities.add_face(mk.call(x0 + fw, x1 - fw, z0 + fw, z1 - fw))
        hole.erase! if hole && hole.valid?
        f = g.entities.grep(Sketchup::Face).first
        f.reverse! if f.normal.y > 0
        f.pushpull(-(d1 - d0) * MM)
        g.material = m
        g.name = name
        g
      rescue StandardError => er
        DabinFurniture.log("붙박이장 부재 오류(#{name}): #{er.class}: #{er.message}")
        nil
      end

      # 붙박이장 안쪽(통·선반·칸막이·목대·속서랍 앞판)의 기본 색: 한솔 시그니처 페즈크림. 무늬 파일은 루비 폴더(tex)에 들어 있어 누가 써도 같은 색으로 나온다
      def self.inner(model)
        name = '다빈_가구_붙박이 내부 (한솔 페즈크림)'
        m = model.materials[name]
        return m if m
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(251, 244, 235)
        f = File.join(File.dirname(__FILE__), 'tex', 'closet_inner.jpg')
        if File.exist?(f)
          m.texture = f
          m.texture.size = [1595.0 * MM, 1595.0 * MM]
        end
        m
      rescue StandardError => er
        DabinFurniture.log("붙박이장 안쪽 색 오류: #{er.class}: #{er.message}")
        m
      end

      # 옆에서 본 모양(pts = [[d, z], ...])을 가로 xa~xb 로 뽑은 부재 (옷봉 · 빌스브로 판). 둥근 곳의 선은 부드럽게 숨긴다
      # 뒷벽에 매립하는 가구용 콘센트 (보내 준 사진 기준): 네모 칸 4개가 가로로 한 줄 — 왼쪽 1칸은 민짜(스위치 자리), 나머지 3칸은 꽂는 자리.
      #   칸 사이와 둘레는 검은 테. 뒷벽에 거의 평평하게 박힌다.   q = { x: 가운데 x, d: 뒷벽 면, z: 아래 끝 }
      def self.outlet_back(ents, model, q)
        ms = 46.0; gp = 5.0; nmod = 4; r = 16.5; seg = 24
        tw = ms * nmod + gp * (nmod + 1); th = ms + gp * 2.0
        g = ents.add_group
        e = g.entities
        wm = Lower::Build.mat2(model, '다빈_매립 콘센트 (화이트)', [238, 238, 234]); im = Lower::Build.mat2(model, '다빈_매립 콘센트 안쪽', [222, 223, 224])
        bm = Lower::Build.mat2(model, '다빈_매립 콘센트 테 (블랙)', [34, 34, 36]); dm = Lower::Build.mat2(model, '다빈_코너 콘센트 구멍', [52, 54, 58])
        fp = lambda { |a, z, k| Geom::Point3d.new((q[:x] + a) * MM, -(q[:d] + k) * MM, (q[:z] + z) * MM) }      # a = 가로(가운데 0), z = 높이, k = 뒷벽에서 나온 거리
        paint = lambda { |fc, m| (fc.material = m; fc.back_material = m) if fc }
        quad = lambda { |a0, a1, z0, z1, k, m| paint.call(e.add_face(fp.call(a0, z0, k), fp.call(a1, z0, k), fp.call(a1, z1, k), fp.call(a0, z1, k)), m) }
        rim = lambda do |a0, a1, z0, z1, k0, k1, m|                # 네모 둘레의 옆면 4장
          [[a0, z0, a1, z0], [a1, z0, a1, z1], [a1, z1, a0, z1], [a0, z1, a0, z0]].each { |x0, y0, x1, y1| paint.call(e.add_face(fp.call(x0, y0, k0), fp.call(x1, y1, k0), fp.call(x1, y1, k1), fp.call(x0, y1 == y0 ? y0 : y0, k1)), m) }
        end
        # 검은 바탕 테 (벽에서 2 나옴)
        quad.call(-tw / 2.0, tw / 2.0, 0.0, th, 2.0, bm)
        rim.call(-tw / 2.0, tw / 2.0, 0.0, th, 0.0, 2.0, bm)
        nmod.times do |i|
          a0 = -tw / 2.0 + gp + (ms + gp) * i; a1 = a0 + ms; z0 = gp; z1 = gp + ms; ac = (a0 + a1) / 2.0; zc = (z0 + z1) / 2.0
          rim.call(a0, a1, z0, z1, 2.0, 5.0, wm)
          if i.zero?                                               # 민짜 칸
            quad.call(a0, a1, z0, z1, 5.0, wm)
            next
          end
          ring = (0...seg).map { |t| an = Math::PI * 2 * t / seg; [ac + r * Math.cos(an), zc + r * Math.sin(an)] }
          quad.call(a0, a1, z0, zc - r, 5.0, wm); quad.call(a0, a1, zc + r, z1, 5.0, wm)
          left = [[a0, zc - r]] + (6..18).to_a.reverse.map { |t| ring[t] } + [[a0, zc + r]]
          right = [[a1, zc + r]] + [6, 5, 4, 3, 2, 1, 0, 23, 22, 21, 20, 19, 18].map { |t| ring[t] } + [[a1, zc - r]]
          [left, right].each { |pl| paint.call(e.add_face(pl.map { |a, z| fp.call(a, z, 5.0) }), wm) }
          seg.times { |t| u = (t + 1) % seg; paint.call(e.add_face(fp.call(*ring[t], 5.0), fp.call(*ring[u], 5.0), fp.call(*ring[u], 3.0), fp.call(*ring[t], 3.0)), im) }
          paint.call(e.add_face(ring.map { |a, z| fp.call(a, z, 3.0) }), im)
          [-9.5, 9.5].each { |px| paint.call(e.add_face((0...10).map { |t| an = Math::PI * 2 * t / 10; fp.call(ac + px + 2.4 * Math.cos(an), zc + 2.4 * Math.sin(an), 3.3) }), dm) }
        end
        e.grep(Sketchup::Edge).each { |ed| fs = ed.faces; ed.soft = ed.smooth = true if fs.size == 2 && fs[0].normal.angle_between(fs[1].normal) < 0.45 }
        g.name = '가구 매립 콘센트 (3구 + 1칸)'
        g
      rescue StandardError => er
        DabinFurniture.log("뒷벽 콘센트 오류: #{er.class}: #{er.message}")
        nil
      end

      # 간접등 빛 (내 간접등 루비의 빛 무늬를 그대로 쓴다): pts = [밝은 쪽 두 점, 사라지는 쪽 두 점] (x, 깊이, 높이). 간접등 루비가 없으면 넣지 않는다
      def self.glow(ents, model, q)
        return nil unless defined?(DabinCove::Builder)
        m = DabinCove::Builder.mat(model, DabinCove.color_name)
        g = ents.add_group
        pts = q[:pts].map { |x, d, z| Geom::Point3d.new(x * MM, -d * MM, z * MM) }
        f = g.entities.add_face(pts)
        uv = [[0.2, 0.02], [0.8, 0.02], [0.8, 0.975], [0.2, 0.975]].map { |x, y| Geom::Point3d.new(x, y, 0) }
        map = []
        pts.each_with_index { |p3, i| map << p3 << uv[i] }
        [true, false].each do |front|
          begin
            f.position_material(m, map, front)
          rescue StandardError
            f.position_material(m, map.first(6), front)
          end
        end
        g.entities.grep(Sketchup::Edge).each { |ed| ed.hidden = true }
        g.casts_shadows = false; g.receives_shadows = false
        g.name = q[:name]
        g.set_attribute('DabinCove', 'cove', true)
        g.layer = model.layers[DabinCove::TAG] || model.layers.add(DabinCove::TAG)
        g
      rescue StandardError => er
        DabinFurniture.log("간접등 넣기 오류: #{er.class}: #{er.message}")
        nil
      end

      def self.xprism(ents, name, m, pts, xa, xb)
        g = ents.add_group
        f = g.entities.add_face(pts.map { |d, z| Geom::Point3d.new(xa * MM, -d * MM, z * MM) })
        f.reverse! if f.normal.x < 0
        f.pushpull((xb - xa) * MM)
        g.entities.grep(Sketchup::Edge).each do |ed|
          next unless ed.faces.size == 2 && ed.faces[0].normal.angle_between(ed.faces[1].normal) < 0.7
          ed.soft = true; ed.smooth = true
        end
        g.material = m
        g.name = name
        g
      rescue StandardError => er
        DabinFurniture.log("붙박이장 부재 오류(#{name}): #{er.class}: #{er.message}")
        nil
      end

      def self.round_rect(d0, z0, d1, z1, r)
        pts = [[d0, z0]]
        [[d1 - r, z0 + r, -90], [d1 - r, z1 - r, 0]].each do |cd, cz, a0|
          0.upto(5) { |i| an = (a0 + 18.0 * i) * Math::PI / 180.0; pts << [cd + r * Math.cos(an), cz + r * Math.sin(an)] }
        end
        pts << [d0, z1]
        pts
      end

      # 플랩 손잡이 (이케아 빌스브로 · 젤라 7717 · 긴 플랩 손잡이 — 제품 사진 기준). 모양 값은 SHAPES, 길이는 z0~z1 로 받는다: 얇은 흰 판이 문 옆날을 타고 앞으로 나와, 문 쪽으로 둥글게 말리는 작은 혀 모양.
      # 길이 140, 끝 두 모서리는 둥글다. 문 뒤에 피스로 고정하는 날개는 안 보이므로 만들지 않는다.
      # 단면 경로 (s = 문 안쪽 방향, f = 앞 방향): 문 옆날을 따라 곧게 → 반지름 17 로 완만하게 휘어 문 앞면 쪽으로 내려옴 → 끝 4 곧게
      def self.billsbro(ents, model, q)
        sh = q[:shape] || SHAPES['ikea']
        m = Lower::Build.mat2(model, sh[:mat], [247, 247, 245])
        th = 1.2; rr = sh[:rr]; hw = (q[:top] ? q[:len] : q[:z1] - q[:z0]) / 2.0; cr = sh[:cr]; sw = sh[:sweep] * Math::PI / 180.0
        # ㄷ자: 문 뒷면에 20 걸치는 발(피스 2개로 고정) → 문 옆날을 감싸고 → 문 앞면 쪽으로 휜다
        bl = 20.0
        path = [[bl, -DT - 1.4]] + (0..4).map { |i| an = (270.0 - 22.5 * i) * Math::PI / 180.0; [0.6 + 2.0 * Math.cos(an), -DT + 0.6 + 2.0 * Math.sin(an)] } + [[-1.4, 2.0]]
        1.upto(16) { |i| an = Math::PI - sw * i / 16.0; path << [-1.4 + rr + rr * Math.cos(an), 2.0 + rr * Math.sin(an)] }     # 문 앞면 쪽으로 휜다
        ae = Math::PI - sw
        path << [path[-1][0] + sh[:tail] * Math.sin(ae), path[-1][1] - sh[:tail] * Math.cos(ae)]                       # 휜 끝에서 그 방향 그대로 곧게
        len = [0.0]
        1.upto(path.size - 1) { |i| len << len[-1] + Math.hypot(path[i][0] - path[i - 1][0], path[i][1] - path[i - 1][1]) }
        tot = len[-1]
        # 끝 모서리(반지름 cr)가 각지지 않게: 모서리 구간을 원을 따라 7.5도씩 잘게 다시 나눈다
        cuts = len + (0..12).map { |i| tot - cr + cr * Math.sin(Math::PI / 2.0 * i / 12.0) }
        cuts = cuts.sort.each_with_object([]) { |l, acc| acc << l if acc.empty? || l - acc[-1] > 0.05 }
        path = cuts.map do |l|
          i = (1...len.size).find { |k| len[k] >= l - 1e-6 } || len.size - 1
          t = (l - len[i - 1]) / (len[i] - len[i - 1])
          [path[i - 1][0] + (path[i][0] - path[i - 1][0]) * t, path[i - 1][1] + (path[i][1] - path[i - 1][1]) * t]
        end
        len = cuts
        nrm = path.each_index.map do |i|
          a = path[[i - 1, 0].max]; b = path[[i + 1, path.size - 1].min]
          l = Math.hypot(b[0] - a[0], b[1] - a[1]); [(b[1] - a[1]) / l, -(b[0] - a[0]) / l]
        end
        half = len.map { |l| l > tot - cr ? hw - cr + Math.sqrt([cr * cr - (l - (tot - cr))**2, 0.0].max) : hw }      # 끝으로 갈수록 모서리가 둥글게 줄어든다
        # 세로(문 옆날): s = 문 안쪽으로, 폭은 위아래 / 가로(서랍 윗날): s = 아래로, 폭은 좌우
        if q[:top]
          pt = lambda { |i, side, k| Geom::Point3d.new((q[:xc] + side * half[i]) * MM, -(q[:df] + path[i][1] + nrm[i][1] * k) * MM, (q[:zt] - (path[i][0] + nrm[i][0] * k)) * MM) }
        else
          zc = (q[:z0] + q[:z1]) / 2.0
          pt = lambda { |i, side, k| Geom::Point3d.new((q[:e] + q[:sg] * (path[i][0] + nrm[i][0] * k)) * MM, -(q[:df] + path[i][1] + nrm[i][1] * k) * MM, (zc + side * half[i]) * MM) }
        end
        g = ents.add_group
        mesh = Geom::PolygonMesh.new
        (path.size - 1).times do |i|
          j = i + 1
          [0.0, th].each { |k| mesh.add_polygon(pt.call(i, -1, k), pt.call(j, -1, k), pt.call(j, 1, k), pt.call(i, 1, k)) }      # 앞면 · 뒷면
          [-1, 1].each { |sd| mesh.add_polygon(pt.call(i, sd, 0.0), pt.call(j, sd, 0.0), pt.call(j, sd, th), pt.call(i, sd, th)) }   # 옆 두께
        end
        [0, path.size - 1].each { |i| mesh.add_polygon(pt.call(i, -1, 0.0), pt.call(i, 1, 0.0), pt.call(i, 1, th), pt.call(i, -1, th)) }   # 양 끝 두께
        g.entities.add_faces_from_mesh(mesh, 0, m, m)
        # 문 뒷면 발에 박힌 피스 2개: 둥근 접시 머리(지름 8 · 가장자리 비스듬히) + 십자 홈
        gp = if q[:top]
               lambda { |s2, y2, w2| Geom::Point3d.new((q[:xc] + w2) * MM, -(q[:df] + y2) * MM, (q[:zt] - s2) * MM) }
             else
               zc2 = (q[:z0] + q[:z1]) / 2.0
               lambda { |s2, y2, w2| Geom::Point3d.new((q[:e] + q[:sg] * s2) * MM, -(q[:df] + y2) * MM, (zc2 + w2) * MM) }
             end
        sm = Lower::Build.mat2(model, '다빈_가구_손잡이 피스 Steel', [176, 178, 182])
        dk = Lower::Build.mat2(model, '다빈_가구_손잡이 피스 홈', [70, 72, 78])
        sc = Geom::PolygonMesh.new
        crosses = []
        [-hw * 0.55, hw * 0.55].each do |wc|
          ring = lambda { |rad, y2| (0...16).map { |i| an = Math::PI * 2 * i / 16.0; gp.call(11.0 + rad * Math.cos(an), y2, wc + rad * Math.sin(an)) } }
          r0 = ring.call(4.0, -DT - 1.4); r1 = ring.call(3.3, -DT - 1.85)
          sc.add_polygon(*r1)
          16.times { |i| j = (i + 1) % 16; sc.add_polygon(r0[i], r0[j], r1[j], r1[i]) }
          a = 2.2; b = 0.45
          crosses << [[-b, -a], [b, -a], [b, -b], [a, -b], [a, b], [b, b], [b, a], [-b, a], [-b, b], [-a, b], [-a, -b], [-b, -b]].map { |u, v| gp.call(11.0 + u, -DT - 1.93, wc + v) }
        end
        g.entities.add_faces_from_mesh(sc, 0, sm, sm)
        crosses.each { |pts| cf = g.entities.add_face(pts); cf.material = dk; cf.back_material = dk }
        g.entities.grep(Sketchup::Edge).each do |ed|
          fs = ed.faces
          ed.soft = ed.smooth = true if fs.size == 2 && fs[0].normal.angle_between(fs[1].normal).then { |an| [an, Math::PI - an].min } < 0.6
        end
        g.name = q[:name]
        g
      rescue StandardError => er
        DabinFurniture.log("빌스브로 만들기 오류: #{er.class}: #{er.message}")
        nil
      end

      # 헤어라인 알루미늄 재질 (결 그림 파일이 있으면 입힌다. 결은 손잡이 길이 방향)
      def self.alu(model)
        name = '다빈_가구_테라칸 손잡이 (헤어라인 실버) Steel'
        m = model.materials[name]
        return m if m
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(202, 204, 207)
        tex = File.join(File.dirname(__FILE__), 'tex', 'alu_hairline.png')
        if File.exist?(tex)
          m.texture = tex
          m.texture.size = [60 * MM, 60 * MM] if m.texture
        end
        m
      rescue StandardError => er
        DabinFurniture.log("알루미늄 재질 오류: #{er.class}: #{er.message}")
        m
      end

      # 테라칸 1M 알루미늄 손잡이. 단면 (u = 문 끝에서 안쪽으로, v = 문 앞면에서 앞으로):
      #   발: u 4~13 · 높이 8 (문에 닿는 면)  /  날개: 발 위에서 u 34 까지 비스듬히 들리는 3T 판, 끝은 둥글다  /  발과 날개가 만나는 안쪽은 둥글게 메움
      # 양 끝 4mm 는 날개 끝이 둥글게 줄어든다 (제품의 곡선 마감)
      def self.terakan(ents, model, q)
        m = alu(model)
        sec = [[4.0, 0.0], [13.0, 0.0], [13.0, 5.0]]
        1.upto(4) { |i| an = Math::PI - Math::PI / 2.4 * i / 4.0; sec << [16.0 + 3.0 * Math.cos(an), 5.0 + 3.0 * Math.sin(an) * 0.9] }            # 안쪽 둥근 메움
        sec += [[24.0, 10.2], [32.4, 12.9]]
        0.upto(6) { |i| an = -Math::PI / 2.0 + 0.31 + Math::PI * i / 6.0; sec << [32.5 + 1.5 * Math.cos(an), 14.4 + 1.5 * Math.sin(an)] }             # 날개 끝 (반달)
        sec += [[24.0, 13.3], [12.0, 9.6], [5.0, 8.0]]
        1.upto(3) { |i| an = Math::PI / 2.0 + Math::PI / 2.0 * i / 3.0; sec << [5.0 + 1.0 * Math.cos(an), 7.0 + 1.0 * Math.sin(an)] }                 # 발 위 모서리
        zs = []
        [0.0, 0.25, 0.7, 1.4, 2.3, 3.2, 4.0].each { |t| zs << [q[:z0] + t, 4.0 - Math.sqrt(16.0 - (4.0 - t)**2)] }
        [4.0, 3.2, 2.3, 1.4, 0.7, 0.25, 0.0].each { |t| zs << [q[:z1] - t, 4.0 - Math.sqrt(16.0 - (4.0 - t)**2)] }
        pt = lambda do |u, v, z, cut|
          u2 = u > 13.0 ? 13.0 + (u - 13.0) * (21.0 - cut * 3.0) / 21.0 : u                     # 끝에서는 날개가 조금씩 짧아진다
          Geom::Point3d.new((q[:e] + q[:sg] * u2) * MM, -(q[:df] + v) * MM, z * MM)
        end
        g = ents.add_group
        mesh = Geom::PolygonMesh.new
        n = sec.size
        (zs.size - 1).times do |k|
          z0, c0 = zs[k]; z1, c1 = zs[k + 1]
          n.times { |i| j = (i + 1) % n; mesh.add_polygon(pt.call(*sec[i], z0, c0), pt.call(*sec[j], z0, c0), pt.call(*sec[j], z1, c1), pt.call(*sec[i], z1, c1)) }
        end
        [zs[0], zs[-1]].each { |z, c| mesh.add_polygon(sec.map { |u, v| pt.call(u, v, z, c) }) }
        g.entities.add_faces_from_mesh(mesh, 0, m, m)
        g.entities.grep(Sketchup::Edge).each do |ed|
          fs = ed.faces
          ed.soft = ed.smooth = true if fs.size == 2 && fs[0].normal.angle_between(fs[1].normal).then { |an| [an, Math::PI - an].min } < 0.5
        end
        # 헤어라인 결이 손잡이 길이(위아래) 방향으로 가게 면마다 맞춘다. 안 되면 기본 맞춤 그대로 둔다
        if m.texture
          g.entities.grep(Sketchup::Face).each do |f|
            begin
              nz = f.normal
              ax = nz.parallel?(Z_AXIS) ? X_AXIS : nz.cross(Z_AXIS)
              vs = f.outer_loop.vertices.map(&:position)
              p0 = vs[0]; p1 = vs.find { |p| p.distance(p0) > 0.01 }; p2 = vs.find { |p| p1 && !p.on_line?([p0, p1]) }
              next unless p1 && p2
              uvp = lambda { |p| Geom::Point3d.new((p - ORIGIN).dot(ax) / (60 * MM), p.z / (60 * MM), 0) }
              f.position_material(m, [p0, uvp.call(p0), p1, uvp.call(p1), p2, uvp.call(p2)], true)
              f.position_material(m, [p0, uvp.call(p0), p1, uvp.call(p1), p2, uvp.call(p2)], false)
            rescue StandardError
              next
            end
          end
        end
        g.name = q[:name]
        g
      rescue StandardError => er
        DabinFurniture.log("테라칸 손잡이 오류: #{er.class}: #{er.message}")
        nil
      end

      # 윗면 막음 판에서, 옆 장 윗면과 맞닿는 가로 선(위·아래 날)을 숨긴다. segs = [[x0, d0, x1, d1], ...]
      def self.hide_joint(pg, segs)
        return if segs.nil? || segs.empty?
        on = lambda do |x, d, q|
          xa, da, xb, db = q
          x >= [xa, xb].min - 0.2 && x <= [xa, xb].max + 0.2 && d >= [da, db].min - 0.2 && d <= [da, db].max + 0.2
        end
        pg.entities.grep(Sketchup::Edge).each do |ed|
          a = ed.start.position; b = ed.end.position
          next if (a.z - b.z).abs > 0.001
          ax = a.x.to_f / MM; ad = -a.y.to_f / MM; bx = b.x.to_f / MM; bd = -b.y.to_f / MM
          ed.hidden = true if segs.any? { |q| on.call(ax, ad, q) && on.call(bx, bd, q) }
        end
      rescue StandardError => er
        DabinFurniture.log("윗면 이음선 숨기기 오류: #{er.class}: #{er.message}")
      end

      def self.build(model, plan, h, dd, o, title = '붙박이장')
        res = Closet.calc(o, plan[:w], h, dd)
        raise res[:error] if res[:error]
        g = model.active_entities.add_group
        tag = model.layers[DOOR_TAG] || model.layers.add(DOOR_TAG)      # 문과 손잡이는 따로 태그 → 설정창의 '문 숨기기' 로 안쪽을 본다
        res[:parts].each do |part|
          outer = %i[door ep mould kick face].include?(part[1])
          pg = DabinFurniture::Builder.box(g.entities, part, outer ? nil : mat(model, part[1]))   # 문·EP·몰딩·좌대는 그룹 색을 따른다 (페인트통 한 번). 안쪽은 안쪽 색 그대로
          pg.set_attribute(DICT, 'paint', true) if pg && outer        # 마감재 루비가 '겉'만 칠하도록 표시
          pg.layer = tag if pg && (part[1] == :door || part[1] == :metal) && !part[0].to_s.include?('노출 서랍')      # 노출 서랍 앞판은 문 숨기기(안쪽 보기)를 해도 그대로 남는다
          hide_joint(pg, res[:hide]) if pg && part[0] == '윗면 막음'
        end
        res[:slabs].each do |nm, kind, pts, za, zb2|
          pg = slab(g.entities, nm, kind == :face ? nil : mat(model, kind), pts, za, zb2)
          pg.set_attribute(DICT, 'paint', true) if pg && kind == :face
          hide_joint(pg, res[:hide]) if pg && nm == '윗면 막음'
        end
        res[:xps].each do |nm, kind, pts, a, b|
          pg = xprism(g.entities, nm, kind == :face ? nil : mat(model, kind), pts, a, b)
          pg.set_attribute(DICT, 'paint', true) if pg && kind == :face
        end
        res[:rings].each { |nm, kind, a, b, za, zb2, fw, d0, d1| ring(g.entities, nm, mat(model, kind), a, b, za, zb2, fw, d0, d1) }
        res[:polys].each do |nm, kind, pts, d0, d1|
          outer2 = %i[kick face ep].include?(kind)                   # 겉 부재는 색을 두지 않는다 (그룹 색을 따른다 — 마감재를 입히면 같이 칠해진다)
          pg = Tall::Build.prism(g.entities, nm, (outer2 ? nil : mat(model, kind)), pts, d0, d1)
          pg.set_attribute(DICT, 'paint', true) if pg && outer2
          next unless pg && kind == :hwhite
          pg.layer = tag
          pg.entities.grep(Sketchup::Edge).each { |ed| fs = ed.faces; ed.soft = ed.smooth = true if fs.size == 2 && fs[0].normal.angle_between(fs[1].normal) < 0.6 }   # 둥근 끝의 선은 숨긴다
        end
        # 옷봉 (검정 무광): 지름 25 둥근 봉 + 양 끝 브래킷 (옆판에 붙는 둥근 받침 지름 50 · 봉을 무는 목 지름 34 · 피스 머리 2개)
        res[:rods].each do |r|
          rg = g.entities.add_group
          bm = Lower::Build.mat2(model, '다빈_가구_옷봉 (블랙)', [40, 40, 42]); km = Lower::Build.mat2(model, '다빈_가구_옷봉 브래킷 (블랙)', [28, 28, 30]); sm = Lower::Build.mat2(model, '다빈_가구_옷봉 피스', [120, 122, 126])
          circ = lambda { |rad, n, dz = 0.0| (0...n).map { |i| t = Math::PI * 2 * i / n; [r[:d] + rad * Math.cos(t), r[:z] + dz + rad * Math.sin(t)] } }
          xprism(rg.entities, '봉', bm, circ.call(12.5, 24), r[:x0] + 18.0, r[:x1] - 18.0)
          [[r[:x0], 1.0], [r[:x1], -1.0]].each do |xw, dir|
            f0, f1 = [xw, xw + dir * 4.0].minmax
            xprism(rg.entities, '브래킷 받침', km, circ.call(25.0, 24), f0, f1)
            c0, c1 = [xw + dir * 4.0, xw + dir * 18.0].minmax
            xprism(rg.entities, '브래킷 목', km, circ.call(17.0, 24), c0, c1)
            s0, s1 = [xw + dir * 4.0, xw + dir * 5.2].minmax
            [-21.0, 21.0].each { |dz| xprism(rg.entities, '피스 머리', sm, circ.call(2.6, 10, dz), s0, s1) }
          end
          rg.name = r[:name]
        end
        (res[:glows] || []).each { |q| glow(g.entities, model, q) }
        (res[:outlets] || []).each { |q| q[:back] ? outlet_back(g.entities, model, q) : Tall::Build.outlet(g.entities, model, q) }
        res[:plates].each { |q| hg = billsbro(g.entities, model, q); hg.layer = tag if hg && !q[:top] }      # 서랍 손잡이는 문 숨기기와 상관없이 남는다
        res[:lofts].each { |q| hg = terakan(g.entities, model, q); hg.layer = tag if hg }
        res[:profs].each { |nm, kind, pts, za, zb2| hg = Tall::Build.prof(g.entities, nm, mat(model, kind), pts, za, zb2); hg.layer = tag if hg }
        # 경첩 달기 · 문 타공 · 문 여닫기 정보 (상부장과 같은 것을 그대로 쓴다. 문에 붙은 손잡이는 문과 함께 돈다)
        Upper::Build.hinges(model, g, res[:hinges]) if res[:hinges] && !res[:hinges].empty? && defined?(Upper::Build) && Upper::Build.respond_to?(:hinges)
        begin                                        # 속서랍: 서랍통 + 언더레일 (하부장 것을 그대로 쓴다)
          if res[:drawers] && !res[:drawers].empty? && defined?(Lower::Build::Rail) && Lower::Build::Rail.respond_to?(:drawers)
            res[:drawers].group_by { |q| q[:df] || res[:drawer_df] }.each { |dfp, ls| Lower::Build::Rail.drawers(model, g, ls, dfp) if dfp }      # 서랍마다 앞판 자리가 달라서 자리별로 나눠 넣는다
          end
        rescue StandardError => er
          DabinFurniture.log("붙박이장 속서랍 레일 넣기 오류: #{er.class}: #{er.message}")
        end
        g.material = mat(model, :door)
        tr = Geom::Transformation.axes(plan[:origin], plan[:right], plan[:out].reverse, Z_AXIS)
        g.transformation = DabinFurniture.et.inverse * tr
        g.name = "#{title} #{plan[:w].round}×#{h.round}×#{dd.round}"
        g.set_attribute(DICT, 'kind', 'closet')
        g.set_attribute(DICT, 'steps', (o[:steps] || []).to_json) if o[:shoe]
        DabinFurniture.snap(g, { '화장대' => 'vanity', '신발장' => 'shoe' }[title] || 'closet', plan[:w], h, dd) if DabinFurniture.respond_to?(:snap)
        g.layer = model.layers[DabinFurniture::TAG] || model.layers.add(DabinFurniture::TAG)
        res
      end
    end

    # 박스를 고르기 전에 설정창만 보여 줄 때 쓰는 예시 (가로 2700 × 높이 2300 × 깊이 600)
    class Ghost
      def scope; 'closet'; end
      def size; [2700.0, 2300.0, 600.0]; end
      def result; Closet.calc(Closet.opts(scope), *size); end
      def ghost?; true; end
      def changed; Panel.push(self); end
      def step(by)
        return if scope == 'vanity'
        pk = Closet.pk(scope)
        Sketchup.write_default(DICT, "#{pk}_n", [[result[:info][:nf].to_i + by, 1].max, 12].min)
        Sketchup.write_default(DICT, "#{pk}_empty", 0)
        Sketchup.write_default(DICT, "#{pk}_manual", 1)            # 손으로 통 수를 정했으면 박스를 골라도 자동으로 되돌리지 않는다
        changed
      end
      def commit; DabinFurniture::Hub.again; end        # 박스를 아직 안 골랐으면 알림창 대신 박스 고르기로 바로 들어간다
      def cancel; Panel.close; end
      def closed; end
    end

    class VGhost < Ghost                       # 화장대 탭의 예시
      def scope; 'vanity'; end
      def size; [1000.0, 2300.0, 600.0]; end
    end

    class Tool
      def initialize(box)
        @box = box
      end

      def scope; 'closet'; end
      def title; { 'vanity' => '화장대', 'shoe' => '신발장' }[scope] || '붙박이장'; end

      def ghost?; false; end

      def activate
        @view = Sketchup.active_model.active_view
        DabinFurniture::Hub.enter(self)
        DabinFurniture::Hub.box = @box
        Panel.swap(self) || Panel.show(self)
        help
        @view.invalidate
      end

      def deactivate(view)
        @done = true
        to_ghost
        DabinFurniture::Hub.leave(self)        # 선택 도구 등으로 나간 것이면 설정창을 다시 띄워 둔다
        view.invalidate
      end

      def resume(view)
        help
        view.invalidate
      end

      def help
        Sketchup.status_text = scope == 'shoe' ? '신발장: ← → = 통 수 | 설정창 그림에서 통을 눌러 오픈장·서랍·우산칸 | Enter = 만들기 | Esc = 취소' : scope == 'vanity' ? '화장대: 설정창에서 모양을 고릅니다 | Enter = 만들기 | Esc = 취소' : '붙박이장: ← → = 통 수 | 설정창 그림에서 통을 눌러 안쪽 구성 | Enter = 만들기 | Esc = 취소'
      end

      def plan; @box[:plan]; end
      def size; [plan[:w], @box[:h], @box[:d]]; end
      # 지금 설정 + (신발장이면) 박스 양 끝의 코너
      def copts
        o = Closet.opts(scope)
        return o unless scope == 'shoe'
        return o.merge(cl: @box[:pre][:l], cr: @box[:pre][:r], steps: floor_steps) if @box[:split] && @box[:pre]      # ㄱ자 덩어리(아직 안 나눔): 모양에서 읽은 코너로 미리 보여 준다
        @corner ||= Closet.sense_corner(Sketchup.active_model, plan, @box[:h], @box[:d], @box[:ents].grep(Sketchup::Group), @box[:sset] ? @box[:uid] : nil)
        pre = @box[:trim] ? (@box[:pre] || {}) : {}                # 먼저 만든 가구 앞까지 줄인 박스: 그쪽은 코너(휠라)로 만난다
        o.merge(cl: pre[:l] || @corner[:l], cr: pre[:r] || @corner[:r], dgl: @corner[:dl], dgr: @corner[:dr], steps: floor_steps)
      end

      # 박스 밑의 바닥 단차 (만들어 둔 신발장을 고칠 때는 만들 때 적어 둔 것을 쓴다 — 이미 내려가 있는 좌대에 가려 다시 잴 수 없어서)
      def floor_steps
        @steps ||= if @box[:edit] && @box[:steps].is_a?(Array) then @box[:steps]
                   else Closet.sense_floor(Sketchup.active_model, plan, @box[:d])
                   end
      end

      def result; Closet.calc(copts, *size); end

      # 이 도구를 떠날 때: 설정창을 닫지 않고 예시 창으로만 바꿔 둔다 (닫았다 다시 띄우면 깜빡인다). 탭이 바뀌는 중이면 닫는다
      def to_ghost
        if DabinFurniture::Hub.mode == scope
          DabinFurniture::Hub.idle_page                            # 예시 화면 대신 기다리는 화면 (창은 그대로 두고 내용만 바꾼다)
        else
          Panel.close
        end
      end

      def changed
        Panel.push(self)
        (@view || Sketchup.active_model.active_view).invalidate
      end

      def onReturn(_view); commit; end

      def step(by)
        return if scope == 'vanity'
        pk = Closet.pk(scope)
        Sketchup.write_default(DICT, "#{pk}_n", [[result[:info][:nf].to_i + by, 1].max, 12].min)
        Sketchup.write_default(DICT, "#{pk}_empty", 0)
        Sketchup.write_default(DICT, "#{pk}_manual", 1)            # 손으로 통 수를 정했으면 박스를 골라도 자동으로 되돌리지 않는다
        changed
      end

      def onKeyDown(key, _repeat, _flags, _view)
        step(-1) if key == VK_LEFT
        step(1) if key == VK_RIGHT
      end
      def onCancel(_reason, _view); cancel; end
      def closed; cancel unless @done; end

      def back
        @done = true
        DabinFurniture::Hub.box = nil
        to_ghost
        Sketchup.active_model.select_tool(DabinFurniture::BoxTool.new)
      end

      def cancel; back; end

      def commit
        DabinFurniture.log("#{title} 만들기 호출: 도구 #{object_id} · 이미 만듦 #{@made ? '예 (건너뜀)' : '아니오'} · #{(caller || []).first(2).map { |q| q.to_s.split('/').last }.join(' ← ')}")
        return if @made                            # 이미 만든 도구(만들기가 여러 번 눌리거나 Enter 가 겹쳐 들어올 때)는 다시 만들지 않는다 — 가구가 겹쳐 생기지 않게
        model = Sketchup.active_model
        res = result
        return UI.messagebox("만들 수 없습니다.\n#{res[:error]}") if res[:error]
        model.start_operation("박스를 #{title}로", true)
        begin
          if @box[:split]                                          # ㄱ자·ㄷ자 덩어리: 클릭할 때는 나누지 않고, 만들 때 비로소 이 다리만 떼어 낸다 (되돌리기 한 번에 덩어리로 돌아간다)
            nbx = DabinFurniture::BoxTool.new.split_box(model, @box, false)
            raise 'ㄱ자 박스에서 이 다리를 떼어 내지 못했습니다.' unless nbx
            @box = nbx
            @corner = nil
          end
          copts                                                    # (코너는 세트를 풀기 전 모습으로 읽어 둔다)
          @box = Closet.open_sets(model, @box, scope)              # 근처의 같은 가구 세트는 다리별 가구로 잠깐 풀어 놓고 만든다 (끝에 다시 합친다)
          Closet.persist(scope)                                    # 만든 설정을 가구에 빠짐없이 적어 두려고 (나중에 가구 인식으로 클릭하면 그대로 뜬다)
          Build.build(model, plan, @box[:h], @box[:d], copts, title)
          gone = @box[:ents].select(&:valid?)
          model.active_entities.erase_entities(gone) unless gone.empty?
          Closet.wrap_legs(model, scope)                           # ㄱ자·ㄴ자·ㄷ자로 만나는 가구들은 한 묶음으로 (하부장 세트와 같다)
          model.commit_operation
          @made = true
          # (만든 뒤에 빈 화면으로 비우지 않는다: 방금 만든 구성이 설정창에 그대로 남는다)
          nil if scope == 'closet' || scope == 'shoe'                      # 하나를 만들고 나면 다음은 빈 화면에서 다시 시작한다
        rescue StandardError => e
          model.abort_operation
          DabinFurniture.log("박스→붙박이장 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
          UI.messagebox("#{title}로 바꾸지 못했습니다.\n#{e.message}")
          return
        end
        back
      end

      def world(x, d, z)
        plan[:origin].offset(plan[:right], x * MM).offset(plan[:out], d * MM).offset(Z_AXIS, z * MM)
      end

      def getExtents
        bb = Geom::BoundingBox.new
        [[0, 0, 0], [plan[:w], @box[:d] + 300, @box[:h]]].each { |q| bb.add(world(*q)) }
        bb
      end

      # 미리보기: 문(파랑) · 노출 서랍(초록) · 손잡이(굵은 선) · 좌대(주황) · EP(보라). 통 번호를 문 위에 적는다
      def draw(view)
        res = result
        return if res[:error]
        inf = res[:info]
        view.line_stipple = ''
        res[:parts].each do |_n, kind, x0, x1, _d0, d1, z0, z1|
          st = { ep: [[120, 90, 200, 90], [100, 70, 180]], kick: [[240, 120, 20, 110], [220, 100, 10]], face: [[40, 160, 110, 70], [20, 120, 80]], mirror: [[120, 190, 230, 90], [60, 130, 170]] }[kind]
          next unless st
          fr = [[x0, z0], [x1, z0], [x1, z1], [x0, z1]].map { |x, z| world(x, d1, z) }
          view.drawing_color = Sketchup::Color.new(*st[0]); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(*st[1]); view.draw(GL_LINE_LOOP, fr)
        end
        inf[:doors].each do |a, b, z0, z1, e, sg, hnd|
          fr = [[a, z0], [b, z0], [b, z1], [a, z1]].map { |x, z| world(x, inf[:df], z) }
          view.drawing_color = Sketchup::Color.new(40, 110, 230, 70); view.draw(GL_POLYGON, fr)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(30, 90, 200); view.draw(GL_LINE_LOOP, fr)
          next unless hnd
          view.line_width = 5; view.drawing_color = Sketchup::Color.new(20, 20, 24)
          view.draw(GL_LINES, [world(e + sg * 12.0, inf[:df] + 10.0, (inf[:hz] || [930.0, 1070.0])[0]), world(e + sg * 12.0, inf[:df] + 10.0, (inf[:hz] || [930.0, 1070.0])[1])])
        end
        inf[:mods].each do |m|
          (m[:xd] || []).each do |z0, z1|
            fr = [[m[:x][0] + 1.5, z0], [m[:x][1] - 1.5, z0], [m[:x][1] - 1.5, z1], [m[:x][0] + 1.5, z1]].map { |x, z| world(x, inf[:df], z) }
            view.drawing_color = Sketchup::Color.new(40, 160, 110, 80); view.draw(GL_POLYGON, fr)
            view.line_width = 2; view.drawing_color = Sketchup::Color.new(20, 120, 80); view.draw(GL_LINE_LOOP, fr)
            xc = (m[:x][0] + m[:x][1]) / 2.0
            view.line_width = 5; view.drawing_color = Sketchup::Color.new(20, 20, 24)
            view.draw(GL_LINES, [world(xc - 60.0, inf[:df] + 10.0, z1 - 8.0), world(xc + 60.0, inf[:df] + 10.0, z1 - 8.0)])
          end
        end
        inf[:mods].each_with_index do |m, k|
          sc = view.screen_coords(world((m[:x][0] + m[:x][1]) / 2.0, inf[:df], size[1] * 0.8))
          next if scope == 'vanity'
          begin
            view.draw_text(Geom::Point3d.new(sc.x - 12, sc.y, 0), "#{k + 1}통", color: Sketchup::Color.new(20, 60, 160), size: 13, bold: true)
          rescue StandardError
            view.draw_text(Geom::Point3d.new(sc.x - 12, sc.y, 0), "#{k + 1}통")
          end
        end
      rescue StandardError => e
        DabinFurniture.log("붙박이장 미리보기 오류: #{e.class}: #{e.message}")
      end
    end

    class SGhost < Ghost                       # 신발장 탭의 예시
      def scope; 'shoe'; end
      def size; [2200.0, 2300.0, 400.0]; end
    end

    class STool < Tool                         # 신발장 탭의 도구
      def scope; 'shoe'; end
    end

    class VTool < Tool                         # 화장대 탭의 도구 (통 하나짜리)
      def scope; 'vanity'; end
    end

    # 문 태그를 켜고 끈다 (안쪽 구성을 보려고). 모델 안의 붙박이장 문 전체에 적용
    def self.doors_on?
      l = Sketchup.active_model.layers[DOOR_TAG]
      l.nil? || l.visible?
    end

    def self.toggle_doors(tool = nil)
      model = Sketchup.active_model
      l = model.layers[DOOR_TAG] || model.layers.add(DOOR_TAG)
      l.visible = !l.visible?
      view = model.active_view
      if l.visible?
        unfront(model)
        # 문을 다시 보이게 하면 화면도 문을 숨기기 전에 보던 자리로 돌아간다
        if @cam_back
          eye, target, up, persp, val = @cam_back
          @cam_back = nil
          nc = Sketchup::Camera.new(eye, target, up, persp)
          persp ? nc.fov = val : nc.height = val
          view.camera = nc, 0.3
        end
      else
        cam = view.camera
        @cam_back = [cam.eye, cam.target, cam.up, cam.perspective?, cam.perspective? ? cam.fov : cam.height]
        front_view(model, 0.3, tool)
      end
      view.invalidate
    rescue StandardError => e
      DabinFurniture.log("문 숨기기 오류: #{e.class}: #{e.message}")
    end

    # 문을 숨기면 붙박이장을 정면에서 보게 화면을 돌린다. 고른 붙박이장이 있으면 그것, 없으면 지금 화면에서 가장 가까운 것.
    #   방이 좁아 뒤로 물러날 자리가 모자라면 그만큼만 물러나고 화각을 넓힌다 (문을 다시 보이게 하면 화각은 되돌린다)
    def self.front_view(model, sec = 0.3, tool = nil)
      view = model.active_view; cam = view.camera
      if tool && !tool.ghost? && tool.plan                       # 지금 만드는 중인 붙박이장(미리보기)이 있으면 그것을 본다
        pl = tool.plan; w, h, dd = tool.size.map { |q| q.mm }
        out = pl[:out].clone; out.normalize!
        right = pl[:right].clone; right.normalize!
        mid = pl[:origin].offset(right, w / 2.0).offset(out, dd)
        mid = Geom::Point3d.new(mid.x, mid.y, pl[:origin].z + h / 2.0)
        z0 = pl[:origin].z
      else
        et = DabinFurniture.et
        list = model.active_entities.grep(Sketchup::Group).select { |g| g.get_attribute(DICT, 'kind') == 'closet' }
        return if list.empty?
        pick = model.selection.grep(Sketchup::Group).find { |g| list.include?(g) }
        box = lambda do |g|
          tr = et * g.transformation; bb = g.definition.bounds
          [tr, (0..7).map { |i| bb.corner(i).transform(tr) }]
        end
        pick ||= list.min_by { |g| c = box.call(g)[1]; Geom::Point3d.new(c.sum(&:x) / 8.0, c.sum(&:y) / 8.0, c.sum(&:z) / 8.0).distance(cam.eye) }
        tr, cs = box.call(pick)
        out = tr.yaxis.reverse; out.normalize!
        right = tr.xaxis; right.normalize!
        o = cs[0]
        dot = lambda { |pt, v| (pt - o) % v }
        xs = cs.map { |q| dot.call(q, right) }; ys = cs.map { |q| dot.call(q, out) }; zs = cs.map(&:z)
        w = xs.max - xs.min; h = zs.max - zs.min; z0 = zs.min
        mid = o.offset(right, (xs.min + xs.max) / 2.0).offset(out, ys.max)
        mid = Geom::Point3d.new(mid.x, mid.y, z0 + h / 2.0)
      end
      asp = view.vpwidth.to_f / [view.vpheight, 1].max
      if cam.perspective?
        half = lambda { |fov| t = Math.tan(fov.degrees / 2.0); [h / 2.0 / t, w / 2.0 / (t * asp)].max * 1.12 }
        fov = cam.fov; need = half.call(fov)
        # 뒤로 물러날 수 있는 거리: 카메라가 서는 높이(가운데)에서도 잰다.
        # (위쪽에서만 재면, 가운데 높이에 튀어나온 벽·창틀이 있을 때 카메라가 그 속에 들어가 화면이 벽 뒷면으로 꽉 찼다)
        frees = [0.5, 0.85].map do |k|
          hit = model.raytest([Geom::Point3d.new(mid.x, mid.y, z0 + h * k).offset(out, 20.mm), out])
          hit ? hit[0].distance(mid) - 80.mm : nil
        end.compact
        free = frees.min
        if free && free < need && free > 300.mm
          @fov_back ||= fov
          fov += 2.0 while fov < 100.0 && half.call(fov) > free
          need = [half.call(fov), free].min
        end
        nc = Sketchup::Camera.new(mid.offset(out, need), mid, Z_AXIS, true, fov)
      else
        nc = Sketchup::Camera.new(mid.offset(out, [w, h].max * 2.0), mid, Z_AXIS, false)
        nc.height = [h, w / asp].max * 1.12
      end
      sec.positive? ? (view.camera = nc, sec) : (view.camera = nc)
    rescue StandardError => e
      DabinFurniture.log("붙박이장 정면 보기 오류: #{e.class}: #{e.message}")
    end

    def self.unfront(model)
      return unless @fov_back
      cam = model.active_view.camera
      cam.fov = @fov_back if cam.perspective?
      @fov_back = nil
    rescue StandardError
      @fov_back = nil
    end

    module Panel
      def self.close
        DabinFurniture::Hub.keep(@dlg)
        DabinFurniture::Hub.shut(@dlg)
      rescue StandardError
        nil
      end

      def self.state(tool)
        o = Closet.opts(tool.scope)
        res = tool.result
        w, h, d = tool.size
        n = res[:info][:n].to_i
        { scope: tool.scope, w: w.round(1), h: h.round(1), d: d.round(1), ghost: tool.ghost?, n: n, auto: o[:n].zero?, handle: o[:handle], half: o[:half], nf: res[:info][:nf].to_i, mould: o[:mould], doors_on: Closet.doors_on?, ep_l: o[:ep_l], ep_r: o[:ep_r], epb: (DabinFurniture.respond_to?(:ep_back?) && DabinFurniture.ep_back? ? true : false),
          mods: (0...n).map { |k| tool.scope == 'shoe' ? Closet.shoe_fix(o[:mods][k]) : (o[:mods][k] || Closet.fix(DEF_MOD)) }, info: res[:info],
          shoe: (tool.scope == 'shoe' ? { sn: o[:sn].to_i, sna: (res[:info][:sn] || 0), ch: o[:ch] ? 1 : 0, float: o[:float] ? 1 : 0, fh: o[:fh].to_f.round, lf: o[:lf] ? 1 : 0, lo: o[:lo] ? 1 : 0, oz: o[:oz].to_f.round, oh: o[:oh].to_f.round, cove: defined?(DabinCove::Builder) ? 1 : 0 } : nil),
          parts: res[:parts].map { |q| [q[1].to_s] + q[2, 6].map { |v| v.round(1) } }, fronts: res[:polys].reject { |q| q[1] == :hwhite || q[1] == :kick }.map { |q| [q[2][0][0].round(1), q[2][1][0].round(1)] + q[5].map { |v| v.round(1) } },
          rods: res[:rods].map { |r| [r[:x0].round(1), r[:x1].round(1), r[:z].round(1)] }, notes: DabinFurniture::Hub.door_notes(res[:parts]) + res[:notes], error: res[:error],
          glows: (res[:glows] || []).map { |g| q = g[:pts]; [q[0][0].round(1), q[1][0].round(1), q[2][2].round(1), q[0][2].round(1)] } }   # 간접등 빛 (가로 두 끝 · 사라지는 높이 · 밝은 높이) → 미리보기 그림
      end

      def self.push(tool)
        return unless @dlg && @dlg.visible?
        return if DabinFurniture::Hub.respond_to?(:owner) && DabinFurniture::Hub.owner != 'DabinFurnitureCloset3'      # 창에 다른 탭이 떠 있으면 보내지 않는다
        @dlg.execute_script("setState(#{state(tool).to_json})")
      rescue StandardError => e
        DabinFurniture.log("붙박이장 설정창 오류: #{e.class}: #{e.message}")
      end

      def self.html(tool)
        <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;font-size:13px}
.head{padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.head span{font-size:12px;font-weight:normal;color:#7a8494;margin-left:8px}
.pic{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:6px;margin:10px 12px 0}
.row{display:flex;gap:10px;padding:10px 12px 0}
.box{flex:1;background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:10px 12px}
.box h4{margin:0 0 8px;font-size:12px;color:#5d6877}
.chips{display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.chips button{border:1px solid #cfd6e0;background:#fff;border-radius:16px;padding:6px 12px;font-family:inherit;font-size:13px;cursor:pointer}
.chips button.on{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.line{display:flex;align-items:center;gap:8px;margin-bottom:8px}.line:last-child{margin-bottom:0}
.line>b{width:70px;font-weight:normal;color:#4a5564}
.num{min-width:44px;text-align:center;font-weight:bold;font-size:14px}
label{display:inline-flex;align-items:center;gap:5px;margin-right:12px}
#notes{font-size:12.5px;line-height:1.6;color:#4a5564}
#notes .err{color:#d03a2e;font-weight:bold}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:10px 12px 12px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
#epat{display:flex;gap:8px;margin-top:8px}#epat .epc{border:1px solid #cfd6e0;background:#fff;border-radius:10px;padding:6px 8px;cursor:pointer;text-align:center;font-size:12px;color:#4a5564;width:150px}
#epat .epc.on{border-color:#1f64d6;box-shadow:0 0 0 2px rgba(31,100,214,.25);color:#1f64d6;font-weight:bold}#epat .epc small{display:block;font-weight:normal;color:#7a8494;font-size:11px}
.epside:not(.rndside){display:none !important}
.step{border:1px solid #d6dae0;border-radius:10px;padding:8px 12px;margin:8px 12px 0;background:#fff}
.sth{font-weight:bold;font-size:14px;cursor:pointer}.sth i{display:inline-block;width:22px;height:22px;line-height:22px;border-radius:11px;background:#1f64d6;color:#fff;text-align:center;font-style:normal;margin-right:8px}
.sth .sum{font-weight:normal;font-size:12.5px;color:#1857c2;margin-left:10px}
.step .bd{display:none}.step.open .bd{display:block;margin-top:8px}.step:not(.open){background:#f6f8fb}.step:not(.open) .sth i{background:#9aa6b8}
.step h4{margin:0 0 8px;font-size:12px;color:#5d6877}
.step .pic{margin:0 0 10px}
.tip{font-size:12px;color:#7a8494;margin:0 0 8px}
.nxl{margin-top:10px}.nx{border:1px solid #1f64d6;background:#fff;color:#1f64d6;border-radius:16px;padding:6px 16px;font-family:inherit;font-size:13px;cursor:pointer}
.cards{display:flex;gap:8px;flex-wrap:wrap}.card{border:1px solid #cfd6e0;background:#fff;border-radius:10px;padding:6px 8px;cursor:pointer;text-align:center;font-size:12px;color:#4a5564;width:150px}
.card.on{border-color:#1f64d6;box-shadow:0 0 0 2px rgba(31,100,214,.25)}.card b{display:block;font-size:13px;color:#1f2733}.card.on b{color:#1f64d6}.card span{display:block;color:#7a8494;font-size:11px}
</style></head><body>
#{DabinFurniture::Hub.tabs_html(tool.scope)}
<div class="head">#{{ 'vanity' => '화장대', 'shoe' => '신발장' }[tool.scope] || '붙박이장'}<span id="size"></span></div>
<div class="pic" id="picwrap" style="display:none"><svg id="pic" viewBox="0 0 680 330" style="display:block;width:100%;height:auto;max-height:68vh"></svg></div>
<div class="step open" id="cs1"><div class="sth" onclick="go(1)"><i>1</i>위 몰딩<span class="sum" id="cu1"></span></div><div class="bd"><div class="tip">옆에서 본 모습 (왼쪽이 벽 · 위가 천장 · 오른쪽이 문)</div><div class="cards" id="mould"></div><div class="line nxl"><button class="nx" onclick="go(2)">다음 ▼</button></div></div></div>
<div class="step" id="cs2"><div class="sth" onclick="go(2)"><i>2</i>양쪽 마감<span class="sum" id="cu2"></span></div><div class="bd"><div class="tip">EP 를 세울 끝을 고릅니다 · 아래 그림은 위에서 본 끝 모습 (아래쪽이 문)</div><label><input type="checkbox" id="ep_l"> 왼쪽 EP</label><label><input type="checkbox" id="ep_r"> 오른쪽 EP</label>
    <div id="epat"></div><div class="line nxl"><button class="nx" onclick="go(3)">다음 ▼</button></div></div></div>
<div class="step" id="cs3"><div class="sth" onclick="go(3)"><i>3</i>손잡이<span class="sum" id="cu3"></span></div><div class="bd"><div class="tip">문 두 짝이 만나는 자리를 앞에서 본 모습</div><div class="cards" id="handle"></div><div class="line nxl"><button class="nx" onclick="go(4)">다음 ▼</button></div></div></div>
<div class="step" id="cs4"><div class="sth" onclick="go(4)"><i>4</i>바닥 띄움<span class="sum" id="cu4"></span></div><div class="bd">
    <div id="shoeall" style="display:none">
      <div class="line"><div class="chips" id="s_float"></div></div>
      <div id="s_flset">
        <div class="line"><b>띄움 높이</b><div class="chips"><button onclick="sg('fh',-10)">−</button><span class="num" id="s_fh"></span><button onclick="sg('fh',10)">+</button></div></div>
        <div class="line"><div class="chips" id="s_lf"></div></div>
      </div>
    </div>
<div class="line nxl"><button class="nx" onclick="go(5)">다음 ▼</button></div></div></div>
<div class="step" id="cs5"><div class="sth" onclick="go(5)"><i>5</i>통 수 · 반통<span class="sum" id="cu5"></span></div><div class="bd"><div id="cntbox"><h4>통 수</h4>
    <div class="chips"><button onclick="sketchup.step(-1)" title="통 하나 빼기 (← 키)">−</button><b id="cn" style="min-width:130px;text-align:center;font-size:14px"></b><button onclick="sketchup.step(1)" title="통 하나 추가 (→ 키)">+</button><button id="cauto" onclick="sketchup.auto()" title="가로에 맞춰 자동으로 채우기">자동</button></div>
    <div class="line" style="margin-top:8px"><b>반통</b><div class="chips"><button id="hadd" onclick="send({half:(S.half=='none'?'r':'none')})" title="문 한 짝짜리 반통을 넣습니다. 그림에서 반통을 끌어 원하는 자리로 옮깁니다"></button></div></div></div>
<div class="line nxl"><button class="nx" onclick="go(6)">다음 ▼</button></div></div></div>
<div class="step" id="cs6"><div class="sth" onclick="go(6)"><i>6</i>통 안쪽 구성<span class="sum" id="cu6"></span></div><div class="bd" id="modbox"><h4 id="selttl"></h4>
    <div id="shoebox" style="display:none">
      <div class="line"><div class="chips" id="s_tg"></div></div>
      <div id="s_opset">
        
        <h4 style="margin-top:10px">오픈장 (모든 통 공통)</h4>
        <div class="line"><b>바닥 높이</b><div class="chips"><button onclick="sg('oz',-50)">−</button><span class="num" id="s_oz"></span><button onclick="sg('oz',50)">+</button></div></div>
        <div class="line"><b>칸 높이</b><div class="chips"><button onclick="sg('oh',-50)">−</button><span class="num" id="s_oh"></span><button onclick="sg('oh',50)">+</button></div></div>
        <div class="line"><b>위·아래 문</b><div class="chips" id="s_ch"></div></div>
        <div class="line"><div class="chips" id="s_lo"></div></div>
      </div>
      <div class="line" id="s_dzrow" style="margin-top:8px"><b>서랍 자리</b><div class="chips"><button onclick="sv('dz',-50,400,2000,900)">▼ 아래로</button><span class="num" id="s_dz"></span><button onclick="sv('dz',50,400,2000,900)">▲ 위로</button></div></div>
      <div class="line" id="s_dhrow" style="margin-top:8px"><b>서랍 크기</b><div class="chips"><button onclick="sv('dh',-10,100,300,160)">−</button><span class="num" id="s_dh"></span><button onclick="sv('dh',10,100,300,160)">+</button></div></div>
      <div class="line" id="s_uhrow" style="margin-top:8px"><b>우산꽂이 높이</b><div class="chips"><button onclick="sv('uh',-50,600,1800,1150)">−</button><span class="num" id="s_uh"></span><button onclick="sv('uh',50,600,1800,1150)">+</button></div></div>
      <div class="line" id="s_uwrow" style="margin-top:8px"><b>우산꽂이 폭</b><div class="chips"><button onclick="su(-10)">−</button><span class="num" id="s_uw"></span><button onclick="su(10)">+</button></div></div>
      <div class="line" style="margin-top:8px"><b id="s_sslab">선반</b><div class="chips"><button onclick="sb(-1)">−</button><span class="num" id="s_ss"></span><button onclick="sb(1)">+</button></div></div>
    </div>
    <div class="line" id="vanrow"><b>화장대</b><div class="chips" id="van"></div></div>
    <div class="line" id="vinrow"><b></b><div class="chips" id="vin"></div></div>
    <div id="vdet">
      <h4 style="margin-top:10px">상단 칸</h4>
      <div class="line"><b>높이</b><div class="chips"><button onclick="vb('th',-50,250,700,400)">−</button><span class="num" id="th"></span><button onclick="vb('th',50,250,700,400)">+</button></div></div>
      <h4 style="margin-top:10px">거울장 칸</h4>
      <div class="line"><b>거울 문</b><div class="chips" id="vm"></div></div>
      <div class="line"><b>상판에서 띄움</b><div class="chips"><button onclick="vb('vg',-10,100,400,200)">−</button><span class="num" id="vg"></span><button onclick="vb('vg',10,100,400,200)">+</button></div></div>
      <h4 style="margin-top:10px">하부 칸</h4>
      <div class="line"><b>상판 높이</b><div class="chips"><button onclick="vhBy(-10)">−</button><span class="num" id="vh"></span><button onclick="vhBy(10)">+</button></div></div>
      <div class="line" id="vnrow"><b>서랍 단 수</b><div class="chips"><button onclick="vb('vn',-1,2,4,3)">−</button><span class="num" id="vn"></span><button onclick="vb('vn',1,2,4,3)">+</button></div></div>
    </div>
    <div class="line" id="splitrow"><b>통 나누기</b><div class="chips" id="split"></div></div>
    <div class="line" id="lowrow"><b>아래 칸 높이</b><div class="chips"><button id="lowm" onclick="lowBy(-50)">−</button><span class="num" id="low" style="min-width:auto"></span><button id="lowp" onclick="lowBy(50)">+</button></div></div>
    <div class="line" id="toprow"><div class="chips" id="top"></div></div>
    <div id="inner"><h4 id="cellttl" style="margin-top:12px;color:#1f64d6"></h4>
    <div class="line"><b>옷봉</b><div class="chips" id="rod"></div></div>
    <div class="line"><b>선반</b><div class="chips"><button onclick="bump('sh',-1)">−</button><span class="num" id="sh"></span><button onclick="bump('sh',1)">+</button></div></div>
    <div class="line" id="drrow"><b>속서랍</b><div class="chips"><button onclick="bump('dr',-1)">−</button><span class="num" id="dr"></span><button onclick="bump('dr',1)">+</button></div></div>
    <h4 style="margin-top:12px"></h4>
    <div class="line"><b>노출 서랍</b><div class="chips"><button onclick="bump('xd',-1)">−</button><span class="num" id="xd"></span><button onclick="bump('xd',1)">+</button><span style="color:#7a8494;font-size:12px">문 밑에 밖으로 보이는 서랍</span></div></div></div>
    <div class="line" id="copyrow"><b></b><div class="chips"><button onclick="copyAll()">이 구성을 모든 통에</button></div></div>
  </div></div>
<div class="row"><div class="box"><div id="notes"></div></div></div>
<div class="foot"><button onclick="sketchup.change(JSON.stringify({reset:1}))" title="통 구성을 처음 상태로 되돌립니다 (손잡이·몰딩·EP 같은 설정은 그대로)">초기화</button><button id="dtog" style="margin-right:auto" onclick="sketchup.doors()"></button><button onclick="sketchup.cancel()">취소</button><button class="ok" onclick="mk()">만들기</button></div>
<script>
var HANDLES=#{HANDLES.to_json},HALVES=#{HALVES.to_json},MOULDS=#{MOULDS.to_json},S=null,SEL=0,SELC='a',CN={a:'왼쪽 칸',b:'오른쪽 칸',u:'위 칸'};
function el(i){return document.getElementById(i);}
function send(x){var v={mods:S.mods,handle:S.handle,mould:S.mould};if(x)for(var k in x)v[k]=x[k];sketchup.change(JSON.stringify(v));}
var DUM={top:1,rod:1,sh:1,dr:2,xd:0,split:0,van:0,vin:0,low:900,b:{rod:0,sh:3,dr:0},u:{rod:1,sh:0,dr:0}};
function cur(){return S.mods[SEL]||S.mods[0]||DUM;}
function cc(){var m=cur();if(SELC=='a'||!m[SELC])return m;return m[SELC];}
function bump(k,by){var m=(k=='xd')?cur():cc(),mx=k=='sh'?8:(k=='xd'?4:5);m[k]=Math.max(0,Math.min(mx,(m[k]||0)+by));send();}
function vb(k,by,lo,hi,def){var m=cur();m[k]=Math.max(lo,Math.min(hi,(m[k]||def)+by));send();}
function vhBy(by){var m=cur(),im=((S.info.mods||[])[SEL]||{}).van||{};m.vh=Math.max(650,Math.min(950,(m.vh||im.ch||800)+by));send();}
function lowBy(by){var m=cur();m.low=Math.max(400,Math.min(1600,(m.low||900)+by));send();}
function tog(id,label,on,fn){chips(id,[[1,label]],on?1:-1,function(){fn(on?0:1);});}
function sv(k,by,lo,hi,def){var m=cur();m[k]=Math.max(lo,Math.min(hi,(m[k]||def)+by));send();}
function su(by){var m=cur();m.uw=Math.max(120,Math.min(400,(m.uw||180)+by));send();}
function sb(by){var sh=S.shoe||{},v=Math.max(0,Math.min(20,((sh.sn||0)?sh.sn:(sh.sna||0))+by));send({sn:v});}
function sg(k,by){var x={};x[k]=(S.shoe[k]||0)+by;send(x);}
function copyAll(){var j=JSON.stringify(cur());S.mods=S.mods.map(function(){return JSON.parse(j);});send();}
function pic(){var o='',W=S.w,H=S.h,k=Math.min(640/W,270/H),x0=(680-W*k)/2,by=292,f=S.info||{};
  function R(a,b,z0,z1,fill,st,sw,ex){return '<rect x="'+(x0+a*k)+'" y="'+(by-z1*k)+'" width="'+Math.max((b-a)*k,0.6)+'" height="'+Math.max((z1-z0)*k,0.6)+'" fill="'+fill+'" stroke="'+(st||'none')+'" stroke-width="'+(sw||0.7)+'" '+(ex||'')+'/>';}
  o+='<rect x="0" y="0" width="680" height="330" rx="8" fill="#eceef2"/><rect x="0" y="'+by+'" width="680" height="38" fill="#d9d2c4"/>';
  (f.mods||[]).forEach(function(m){o+=R(m.x[0],m.x[1],((S.shoe&&S.shoe.float)?S.shoe.fh:60),(S.mould=='none'?H:H-60),'#fbfbf9','#5d6877',0.8);});
  (S.parts||[]).forEach(function(p){if(p[0]=='kick')o+=R(p[1],p[2],p[5],p[6],'#d0cec7','#5d6877');if(p[0]=='ep')o+=R(p[1],p[2],p[5],p[6],'#e1dfd8','#5d6877');if(p[0]=='mould')o+=R(p[1],p[2],p[5],p[6],'#dcd9d0','#5d6877');});
  (S.parts||[]).forEach(function(p){if(p[0]!='body')return;if((p[2]-p[1])>30&&(p[6]-p[5])>30)return;o+=R(p[1],p[2],p[5],p[6],'#e9e7e1','#5d6877',0.6);});
  if(S.scope=='shoe'&&f.kickp){o+='<polygon points="'+f.kickp.map(function(q){return (x0+q[0]*k)+','+(by-q[1]*k);}).join(' ')+'" fill="#d0cec7" stroke="#5d6877" stroke-width="0.7"/>';}
  if(S.scope=='shoe'){(f.mods||[]).forEach(function(m){if(m.nz)o+=R(m.nx[0],m.nx[1],m.nz[0],m.nz[1],'#fdf3d2','#5d6877',0.9);if(m.dq)o+=R((m.dqx||m.x)[0],(m.dqx||m.x)[1],m.dq[0],m.dq[1],'#ebe9e3','#5d6877',0.9);});
    (S.parts||[]).forEach(function(p){if(p[0]=='metal')o+=R(p[1],p[2],p[5],p[6],'#c9cdd3','#7a8494',0.5);});
    (f.mods||[]).forEach(function(m){var u=m.um;if(!u)return;var ux=x0+u[0]*k,uw=(u[1]-u[0])*k,zb=by-u[2]*k;
      [[0.36,'#3f6fb5'],[0.66,'#c9523f']].forEach(function(q){var cx=ux+uw*q[0],top=zb-Math.min(900,u[3]-u[2]-60)*k,cz=zb-95*k;
        o+='<path d="M'+cx+' '+(zb-8*k)+' L'+cx+' '+(top+10)+'" stroke="#4a4f57" stroke-width="1.2" fill="none"/>';
        o+='<path d="M'+cx+' '+(top+10)+' q0 -7 5 -7 q5 0 5 6" stroke="#4a4f57" stroke-width="1.6" fill="none"/>';
        o+='<path d="M'+cx+' '+(zb-8*k)+' L'+(cx-uw*0.11)+' '+(cz-380*k)+' Q'+cx+' '+(cz-520*k)+' '+(cx+uw*0.11)+' '+(cz-380*k)+' Z" fill="'+q[1]+'" stroke="#2f3338" stroke-width="0.7"/>';});});}
  // 간접등: 켜면 미리보기에도 빛이 보인다 (밝은 쪽에 등 줄, 아래로 갈수록 옅어지는 빛)
  if((S.glows||[]).length){o+='<defs><linearGradient id="glw" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffb81f" stop-opacity="0.95"/><stop offset="1" stop-color="#ffd76a" stop-opacity="0.05"/></linearGradient></defs>';
    S.glows.forEach(function(g){var up=g[3]>=g[2],za=Math.min(g[2],g[3]),zb=Math.max(g[2],g[3]),gx=x0+g[0]*k,gw=Math.max((g[1]-g[0])*k,1),gy=by-zb*k,gh=Math.max((zb-za)*k,2);
      o+='<rect x="'+gx+'" y="'+gy+'" width="'+gw+'" height="'+gh+'" fill="url(#glw)" style="pointer-events:none"'+(up?'':' transform="rotate(180 '+(gx+gw/2)+' '+(gy+gh/2)+')"')+'/>';
      o+='<line x1="'+gx+'" y1="'+(up?gy+1:gy+gh-1)+'" x2="'+(gx+gw)+'" y2="'+(up?gy+1:gy+gh-1)+'" stroke="#ff9d00" stroke-width="2.4" style="pointer-events:none"/>';});}
  (S.fronts||[]).forEach(function(q){o+=R(q[0],q[1],q[2],q[3],'#f3f1ec','#5d6877',0.8);var cx=x0+(q[0]+q[1])/2*k,y=by-q[3]*k;o+='<path d="M'+(cx-9)+' '+y+' l3 5 h12 l3 -5" fill="#fbfbf9" stroke="#5d6877" stroke-width="0.8"/>';});
  (S.rods||[]).forEach(function(r){var y=by-r[2]*k;o+='<line x1="'+(x0+r[0]*k)+'" y1="'+y+'" x2="'+(x0+r[1]*k)+'" y2="'+y+'" stroke="#2a2a2c" stroke-width="3.2" stroke-linecap="round"/>';
    for(var i=1;i<=3;i++){var hx=x0+(r[0]+(r[1]-r[0])*i/4)*k;o+='<path d="M'+hx+' '+y+' v6 l-9 7 h18 l-9 -7" fill="none" stroke="#b9bdc4" stroke-width="1"/>';}});
  (f.mods||[]).forEach(function(m){var v=m.van;if(!v)return;
    if(v.knee)o+=R(v.knee[0],v.knee[1],v.knee[2],v.knee[3],'#d9dde3','#8a93a0',0.6);
    (v.lowd||[]).forEach(function(q){o+=R(q[0],q[1],q[2],q[3],'#e4e2dc','#7a8494',0.8);});
    (v.fronts||[]).forEach(function(q){o+=R(q[0],q[1],q[2],q[3],v['in']?'#f3f1ec':'#ebe9e3','#5d6877',0.9);
      if(!v['in']&&v.kind==1){var xc=x0+(q[0]+q[1])/2*k;o+='<rect x="'+(xc-60*k)+'" y="'+(by-q[3]*k-1)+'" width="'+(120*k)+'" height="4" rx="1.5" fill="#fff" stroke="#3a3f47" stroke-width="0.9"/>';}});
    o+=R(v.x[0],v.x[1],v.ch-20,v.ch,'#cfccc3','#5d6877',0.9);
    var mw=(v.mirror[1]-v.mirror[0])/v.nm;for(var i=0;i<v.nm;i++){var a=v.mirror[0]+mw*i;o+=R(a+1,a+mw-1,v.mirror[2],v.mirror[3],'#cfe4ef','#8d9299',1.8);
      var gx=x0+(a+mw*0.25)*k,gy=by-(v.mirror[2]+(v.mirror[3]-v.mirror[2])*0.3)*k;o+='<line x1="'+gx+'" y1="'+gy+'" x2="'+(gx+mw*0.35*k)+'" y2="'+(gy-mw*0.5*k)+'" stroke="#fff" stroke-width="2" stroke-opacity="0.8"/>';}
    if(v.knee)o+='<text x="'+(x0+(v.knee[0]+v.knee[1])/2*k)+'" y="'+(by-(v.knee[2]+v.knee[3])/2*k+(v.lowd&&v.lowd.length?-((v.knee[3]-v.knee[2])/2*k)+11:4))+'" font-size="9.5" fill="#6a7482" text-anchor="middle">의자 자리</text>';});
  (f.doors||[]).forEach(function(d){o+=R(d[0],d[1],d[2],d[3],'#1f64d6','#1f64d6',1,'fill-opacity="0.05" stroke-dasharray="5 4"');
    if(d[6]===false)return;var hx=x0+(d[4]+d[5]*(S.handle=='bar'?19:10))*k;if(S.handle=='bar'){var hb=f.hz||[500,1500];o+='<rect x="'+(hx-Math.max(15*k,2))+'" y="'+(by-hb[1]*k)+'" width="'+Math.max(30*k,4)+'" height="'+((hb[1]-hb[0])*k)+'" rx="1.5" fill="#c9cbd0" stroke="#6a6f77" stroke-width="0.9"/>';}
    else{var hz=(d.length>8)?[d[7],d[8]]:(f.hz||[930,1070]);o+='<rect x="'+(hx-3)+'" y="'+(by-hz[1]*k)+'" width="6" height="'+((hz[1]-hz[0])*k)+'" rx="2.5" fill="#fff" stroke="#3a3f47" stroke-width="1.1"/>';}});
  (f.mods||[]).forEach(function(m){(m.xd||[]).forEach(function(z){o+=R(m.x[0]+1.5,m.x[1]-1.5,z[0],z[1],'#ebe9e3','#5d6877',0.9);var xc=x0+(m.x[0]+m.x[1])/2*k;o+='<rect x="'+(xc-60*k)+'" y="'+(by-z[1]*k-1)+'" width="'+(120*k)+'" height="4" rx="1.5" fill="#fff" stroke="#3a3f47" stroke-width="0.9"/>';});});
  (f.mods||[]).forEach(function(m,i){var on=i==SEL;o+='<rect data-i="'+i+'" x="'+(x0+m.x[0]*k)+'" y="'+(by-H*k)+'" width="'+((m.x[1]-m.x[0])*k)+'" height="'+(H*k)+'" fill="#1f64d6" fill-opacity="'+(on?0.07:0)+'" stroke="'+(on?'#1f64d6':'none')+'" stroke-width="2.4" style="cursor:pointer"/>';
    o+='<text x="'+(x0+(m.x[0]+m.x[1])/2*k)+'" y="'+(by+17)+'" font-size="12" font-weight="bold" fill="'+(on?'#1f64d6':'#4a5564')+'" text-anchor="middle">'+(i+1)+'통'+((m.x[1]-m.x[0])<S.info.mw-1?'(반)':'')+' · '+Math.round(m.x[1]-m.x[0])+'</text>';
    if(m.top){o+='<text x="'+(x0+(m.x[0]+m.x[1])/2*k)+'" y="'+(by-(m.top[0]+m.top[1])/2*k+4)+'" font-size="10.5" fill="#8a93a0" text-anchor="middle">상단 칸</text>';}});
  // 나눈 칸: 칸을 누르면 그 칸을 고른다 (고른 칸은 주황 테두리)
  (f.mods||[]).forEach(function(m,i){if(S.scope=='shoe'||(m.cells||[]).length<2)return;m.cells.forEach(function(c){var on=(i==SEL&&c[0]==SELC);
    o+='<rect data-i="'+i+'" data-c="'+c[0]+'" x="'+(x0+c[1]*k)+'" y="'+(by-c[4]*k)+'" width="'+((c[2]-c[1])*k)+'" height="'+((c[4]-c[3])*k)+'" fill="#f08a24" fill-opacity="'+(on?0.13:0)+'" stroke="'+(on?'#f08a24':'none')+'" stroke-width="2.2" style="cursor:pointer"/>';});});
  o+='<text x="340" y="'+(by+33)+'" font-size="11.5" fill="#7a8494" text-anchor="middle">전체 '+Math.round(W)+' × '+Math.round(H)+' — 통(나눈 칸)을 누르면 안쪽 구성 · 끌면 자리 옮기기 · Delete = 그 통 빼기 (점선 = 문)</text>';
  if(!(f.mods||[]).length&&S.scope!='vanity'){o+=R(0,W,0,H,'#fbfbf9','#9aa3b0',1,'stroke-dasharray="6 5"');o+='<text x="340" y="'+(by-H*k/2+5)+'" font-size="15" font-weight="bold" fill="#7a8494" text-anchor="middle">빈 화면 — 아래 통 수에서 + 를 누르세요</text>';}
  o+='<rect id="mk" x="0" y="'+(by-H*k-4)+'" width="4" height="'+(H*k+8)+'" rx="2" fill="#f08a24" style="display:none;pointer-events:none"/>';PG={x0:x0,k:k};
  (S.parts||[]).forEach(function(p){if(p[0]!='door'||p[2]-p[1]<80||p[6]-p[5]<60)return;o+='<text x="'+(x0+(p[1]+p[2])/2*k)+'" y="'+(by-(p[5]+p[6])/2*k+(p[6]-p[5]>400?-14:4))+'" font-size="10.5" font-weight="bold" fill="#1857c2" text-anchor="middle" style="pointer-events:none">'+Math.round(p[2]-p[1])+'</text>';});
  el('pic').innerHTML=o;}
// 통을 고르고 Delete 를 누르면 그 통을 뺀다 (남은 통이 그 자리를 나눠 채운다). 반통을 빼면 반통이 없어진다
document.addEventListener('keydown',function(e){if(e.key!='Delete'||!S||S.scope=='vanity')return;if(/^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName))return;
  var ms=(S.info&&S.info.mods)||[];if(!ms.length||SEL<0||SEL>=S.mods.length)return;e.preventDefault();
  if(ms.length==1){S.mods=[];send({empty:1});return;}
  var hi=-1;for(var q=0;q<ms.length;q++){if((ms[q].x[1]-ms[q].x[0])<S.info.mw-1)hi=q;}
  var i=SEL;S.mods.splice(i,1);if(SEL>=S.mods.length)SEL=S.mods.length-1;SELC='a';
  if(i==hi)send({half:'none'});else if(hi>=0)send({n:S.nf-1,hpos:(i<hi?hi-1:hi)});else send({n:S.nf-1});});
// 통을 끌어서 다른 통 사이로 옮긴다 (하부장처럼). 그냥 누르면 그 통(칸)을 고른다
var PG=null,DRAG=null;
function svgX(e){var sv=el('pic'),p=sv.createSVGPoint();p.x=e.clientX;p.y=e.clientY;return p.matrixTransform(sv.getScreenCTM().inverse()).x;}
function modAt(x){var ms=(S&&S.info&&S.info.mods)||[];for(var i=0;i<ms.length;i++){if(x>=PG.x0+ms[i].x[0]*PG.k&&x<PG.x0+ms[i].x[1]*PG.k)return i;}return -1;}
function dropAt(x){var i=modAt(x);if(i<0||!DRAG)return null;var m=S.info.mods[i],mid=PG.x0+(m.x[0]+m.x[1])/2*PG.k,pos=x<mid?i:i+1;return {lx:pos==i?m.x[0]:m.x[1],to:pos>DRAG.i?pos-1:pos};}
el('pic').onmousedown=function(e){if(!PG||!S)return;var i=modAt(svgX(e));if(i<0)return;var t=e.target;DRAG={i:i,c:(t&&t.getAttribute&&t.getAttribute('data-c'))||'a',x:e.clientX,mv:false};e.preventDefault();};
document.addEventListener('mousemove',function(e){if(!DRAG)return;if(Math.abs(e.clientX-DRAG.x)>6)DRAG.mv=true;var mk=el('mk');if(!mk)return;var d=DRAG.mv?dropAt(svgX(e)):null;
  if(d&&d.to!=DRAG.i){mk.setAttribute('x',PG.x0+d.lx*PG.k-2);mk.style.display='';el('pic').style.cursor='grabbing';}else{mk.style.display='none';}});
document.addEventListener('mouseup',function(e){if(!DRAG)return;var g=DRAG,d=g.mv?dropAt(svgX(e)):null;DRAG=null;el('pic').style.cursor='';
  if(d&&d.to!=g.i&&g.i<S.mods.length&&d.to<S.mods.length){var m=S.mods.splice(g.i,1)[0];S.mods.splice(d.to,0,m);SEL=d.to;if(typeof SELC!='undefined')SELC='a';
    var ms=S.info.mods,hi=-1;for(var q=0;q<ms.length;q++){if((ms[q].x[1]-ms[q].x[0])<S.info.mw-1)hi=q;}      // 반통도 같이 따라 옮긴다
    if(hi>=0){if(hi==g.i)hi=d.to;else{if(g.i<hi)hi--;if(d.to<=hi)hi++;}send({hpos:hi});}else send();}
  else{SEL=g.i;if(typeof SELC!='undefined')SELC=g.c;setState(S);}});

function chips(id,list,val,fn){var h='';list.forEach(function(q){h+='<button data-k="'+q[0]+'" class="'+(String(q[0])==String(val)?'on':'')+'">'+q[1]+'</button>';});el(id).innerHTML=h;
  Array.prototype.forEach.call(el(id).children,function(b){b.onclick=function(){fn(b.getAttribute('data-k'));};});}
function setState(s){S=s;if(SEL>=s.mods.length)SEL=s.mods.length-1;if(SEL<0)SEL=0;var m=cur()||{top:1,rod:1,sh:1,dr:2,xd:0,split:0,van:0,vin:0,low:900,b:{},u:{}};
  el('modbox').style.visibility=s.mods.length?'':'hidden';
  el('size').textContent=s.ghost?'예시 크기 — 박스 앞면을 클릭하면 그 자리에 만듭니다':'박스 '+Math.round(s.w)+' × '+Math.round(s.h)+' × '+Math.round(s.d);
  var im=(s.info.mods||[])[SEL]||{};
  var sp=im.split||0,keys=(im.cells||[]).map(function(c){return c[0];});if(keys.indexOf(SELC)<0)SELC='a';
  el('selttl').textContent=(s.scope=='vanity')?'화장대 모양':(SEL+1)+'통 (그림에서 통이나 칸을 눌러 고릅니다)';
  var VS=(s.scope=='vanity'),vanOn=!!im.van,SS=(s.scope=='shoe');
  el('shoebox').style.display=SS?'':'none';el('shoeall').style.display=SS?'':'none';el('vanrow').style.display=SS?'none':'flex';
  if(SS){var sh=s.shoe||{};
    // 켜고 끄는 것은 버튼 하나: 누르면 파랗게 켜지고 그에 딸린 설정이 아래에 나온다
    var th='';[['op','오픈장'],['dw','중간 서랍'],['um','우산꽂이']].forEach(function(q){th+='<button data-k="'+q[0]+'" class="'+(m[q[0]]?'on':'')+'">'+q[1]+'</button>';});el('s_tg').innerHTML=th;
    Array.prototype.forEach.call(el('s_tg').children||[],function(b){b.onclick=function(){var k=b.getAttribute('data-k');m[k]=m[k]?0:1;send();};});
    el('s_opset').style.display=m.op?'':'none';el('s_uwrow').style.display=el('s_uhrow').style.display=m.um?'flex':'none';el('s_dhrow').style.display=m.dw?'flex':'none';el('s_dzrow').style.display=(m.dw&&!im.op)?'flex':'none';el('s_dz').textContent=(im.dq?Math.round(im.dq[1]):Math.round(m.dz||900));el('s_dh').textContent=Math.round(m.dh||160);el('s_uh').textContent=Math.round(m.uh||1150);el('s_uw').textContent=Math.round(m.uw||180);
    el('s_ss').textContent=(sh.sn||0)?sh.sn+'단':'자동 · '+(sh.sna||0)+'단';el('s_sslab').textContent='선반 (모든 통 · 높이 맞춤)';el('s_fh').textContent=sh.fh;el('s_oz').textContent=sh.oz;el('s_oh').textContent=sh.oh;
    chips('s_ch',[[0,'손잡이'],[1,'목찬넬']],sh.ch||0,function(v){send({ch:+v});});
    tog('s_float','하부 띄움',sh.float,function(v){send({float:v});});el('s_flset').style.display=sh.float?'':'none';
    tog('s_lf',sh.cove?'하부 간접등':'간접등 루비가 없습니다',sh.cove&&sh.lf,function(v){if(sh.cove)send({lf:v});});
    tog('s_lo',sh.cove?'오픈장 간접등':'간접등 루비가 없습니다',sh.cove&&sh.lo,function(v){if(sh.cove)send({lo:v});});}
  chips('van',(VS?[]:[[0,'없음']]).concat([[1,'서랍형'],[2,'의자형']]),m.van||0,function(v){m.van=+v;send();});
  el('vinrow').style.display=(m.van>0)?'flex':'none';
  chips('vin',[[0,'노출'],[1,'매립 (문 안에)']],m.vin||0,function(v){m.vin=+v;send();});
  el('vdet').style.display=(m.van>0)?'':'none';
  if(m.van>0){var iv=im.van||{};el('th').textContent=Math.round(m.th||400);el('vg').textContent=Math.round(m.vg||200);el('vh').textContent=Math.round(iv.ch||m.vh||0);el('vn').textContent=m.vn||3;el('vnrow').style.display=(m.van==1)?'flex':'none';
    chips('vm',[[0,'자동'],[1,'1짝'],[2,'2짝'],[3,'3짝']],m.vm||0,function(v){m.vm=+v;send();});}
  el('splitrow').style.display=(m.van>0||SS)?'none':'flex';el('inner').style.display=(m.van>0||SS)?'none':'';el('toprow').style.display=SS?'none':'flex';if(SS){el('vinrow').style.display='none';el('vdet').style.display='none';}
  el('cntbox').style.display=VS?'none':'';el('copyrow').style.display=VS?'none':'flex';
  chips('split',[[0,'안 나눔'],[1,'아래만 반으로'],[2,'세로로 반']],m.split||0,function(v){m.split=+v;SELC='a';send();});
  el('lowrow').style.display=(m.split==1&&!(m.van>0)&&!SS)?'flex':'none';el('low').textContent=im.fit?('서랍에 맞춤 · '+im.low):Math.round(m.low||900);el('lowm').style.display=el('lowp').style.display=im.fit?'none':'';
  tog('top','상단 칸',m.top,function(v){m.top=v;send();});
  var c=cc(),ci=(im.cells||[]).filter(function(q){return q[0]==SELC;})[0]||[];
  el('cellttl').textContent=sp?('고른 칸: '+(sp==1&&SELC!='u'?'아래 ':'')+CN[SELC]+(m.split&&!sp?'':'')):((m.split?'통이 좁거나 낮아서 나누지 못했습니다 — ':'')+'통 안쪽');
  if(sp==0)chips('rod',[[0,'없음'],[1,'1단 (긴 옷)'],[2,'2단']],c.rod,function(v){c.rod=+v;send();});
  else tog('rod','옷봉',c.rod,function(v){c.rod=v;send();});
  el('drrow').style.display=(SELC=='u')?'none':'flex';
  var ns=(ci[6]==null?c.sh:ci[6]),nd=(ci[5]==null?c.dr:ci[5]);
  el('sh').textContent=c.sh+(ns!=c.sh?' → '+ns:'');el('dr').textContent=(c.dr||0)+(nd!=(c.dr||0)?' → '+nd:'');el('xd').textContent=(m.xd||0)+((im.xd||[]).length!=(m.xd||0)?' → '+(im.xd||[]).length:'');
  el('cn').textContent=s.nf+'통'+(s.half!='none'?' + 반통':'')+' · 한 통 '+Math.round(s.info.mw);
  el('hadd').textContent=(s.half=='none')?'+ 반통 추가':'− 반통 빼기';el('hadd').className=(s.half=='none')?'':'on';el('cauto').className=s.auto?'on':'';
  var cardsOf=function(id,map,cur,key,picf,subs){var h='';for(var k in map)h+='<div class="card'+(k==cur?' on':'')+'" data-k="'+k+'">'+picf(k)+'<b>'+map[k]+'</b><span>'+(subs[k]||'')+'</span></div>';el(id).innerHTML=h;
    [].forEach.call(el(id).querySelectorAll('.card'),function(c){c.onclick=function(){var v={};v[key]=c.getAttribute('data-k');send(v);};});};
  cardsOf('handle',HANDLES,s.handle,'handle',handPic,{ikea:'문 끝에 붙는 짧은 손잡이 120',f7717:'문 끝에 붙는 플랩 손잡이 140',none:'눌러서 여는 문 (푸시)'});
  cardsOf('mould',MOULDS,s.mould,'mould',mouldPic,{none:'문이 맨 위까지',in:'문 뒤에 서고 문 위로 20 보임',surround:'문과 같은 면으로 60'});
  el('dtog').textContent=s.doors_on?'모델의 붙박이장 문 숨기기 (안쪽 보기)':'모델의 붙박이장 문 다시 보이기';
  el('ep_l').checked=s.ep_l;el('ep_r').checked=s.ep_r;
  (function(){          // EP 자리: 문 뒤 / 문짝과 맞춤 — 위에서 본 끝 모습 그림으로 고른다 (탭 줄에 있던 버튼을 여기로 옮겼다)
    var pic=function(b){var q='<svg viewBox="0 0 150 84" width="134" height="75"><rect x="46" y="12" width="96" height="46" fill="#fbfbf9" stroke="#5d6877"/>';
      q+='<rect x="34" y="12" width="12" height="'+(b?46:58)+'" fill="#c9ccd2" stroke="#5d6877"/>';
      q+='<rect x="'+(b?34:48)+'" y="60" width="'+(b?108:94)+'" height="10" fill="#1f64d6" fill-opacity="0.25" stroke="#1f64d6"/>';
      q+='<text x="90" y="82" font-size="10" fill="#1f64d6" text-anchor="middle">문</text><text x="40" y="9" font-size="10" fill="#4a5564" text-anchor="middle">EP</text></svg>';return q;};
    var box=el('epat');if(!box)return;
    box.style.display=(s.ep_l||s.ep_r)?'flex':'none';
    box.innerHTML='<div class="epc'+(s.epb?' on':'')+'" data-e="back">'+pic(true)+'EP · 문 뒤<small>문이 EP 앞날을 덮음</small></div><div class="epc'+(s.epb?'':' on')+'" data-e="front">'+pic(false)+'EP · 문짝과 맞춤<small>EP 가 앞에서 보임</small></div>';
    [].forEach.call(box.querySelectorAll('.epc'),function(c){c.onclick=function(){send({eps:c.getAttribute('data-e')});};});})();
  var n='';if(s.error)n+='<div class="err">'+s.error+'</div>';(s.notes||[]).forEach(function(t){n+='<div>· '+t+'</div>';});
  if(!SS&&(ns!=c.sh||(SELC!='u'&&nd!=(c.dr||0))))n+='<div>· '+(SEL+1)+'통: 자리가 모자라 선반·속서랍 수를 줄여서 만들었습니다 (→ 뒤의 숫자).</div>';
  el('notes').innerHTML=n;pic();
  // 단계 요약 · 보이는 단계 (신발장만 '바닥 띄움' · 화장대는 '통 수' 없음)
  el('cu1').textContent=MOULDS[s.mould]||'';
  el('cu2').textContent=(!s.ep_l&&!s.ep_r)?'EP 없음':((s.ep_l&&s.ep_r)?'양쪽 EP':(s.ep_l?'왼쪽 EP':'오른쪽 EP'))+' · '+(s.epb?'문 뒤':'문짝과 맞춤');
  el('cu3').textContent=HANDLES[s.handle]||'';
  el('cu4').textContent=SS?(((s.shoe||{}).float)?'띄움 '+(s.shoe||{}).fh:'바닥까지'):'';
  el('cu5').textContent=el('cn').textContent;
  el('cu6').textContent=VS?'화장대':(SEL+1)+'통을 고르는 중';
  el('cs4').setAttribute('data-off',SS?'0':'1');el('cs5').setAttribute('data-off',VS?'1':'0');steps();}
var OPEN=1;
function steps(){var i,e;for(i=OPEN;i<=6;i++){e=el('cs'+i);if(e&&e.getAttribute('data-off')!='1'){OPEN=i;break;}}
  var k=0;for(i=1;i<=6;i++){e=el('cs'+i);if(!e)continue;var vis=e.getAttribute('data-off')!='1';e.style.display=vis?'':'none';if(vis){k++;e.querySelector('.sth i').textContent=k;}e.className='step'+(i==OPEN&&vis?' open':'');}
  // 통 그림은 통을 만지는 단계(통 수 · 통 안쪽 구성)를 펼쳤을 때만, 그 단계 안에 보인다 (상부장 · 하부장과 같다)
  var pw=el('picwrap'),show=(OPEN==5||OPEN==6);
  if(show){var bd=el('cs'+OPEN).querySelector('.bd');if(pw.parentNode!==bd)bd.insertBefore(pw,bd.firstChild);}
  pw.style.display=show?'':'none';}
function go(n){OPEN=n;steps();}
function mouldPic(k){var o='<svg viewBox="0 0 150 90" width="134" height="80"><rect x="6" y="4" width="8" height="84" fill="#c9ccd2"/><rect x="6" y="4" width="138" height="6" fill="#c9ccd2"/>';
  var top=k=='none'?13:(k=='in'?24:30);
  o+='<rect x="14" y="'+top+'" width="92" height="'+(88-top)+'" fill="#fbfbf9" stroke="#5d6877"/>';
  if(k=='in')o+='<rect x="86" y="11" width="16" height="13" fill="#e1dfd8" stroke="#5d6877"/>';
  if(k=='surround')o+='<rect x="92" y="11" width="22" height="19" fill="#e1dfd8" stroke="#5d6877"/>';
  var dt=k=='none'?12:(k=='in'?18:31);
  o+='<rect x="108" y="'+dt+'" width="6" height="'+(88-dt)+'" fill="#1f64d6" fill-opacity="0.25" stroke="#1f64d6"/><text x="128" y="56" font-size="10" fill="#1f64d6" text-anchor="middle">문</text></svg>';return o;}
function handPic(k){var o='<svg viewBox="0 0 150 90" width="134" height="80"><rect x="8" y="6" width="66" height="80" fill="#fbfbf9" stroke="#5d6877"/><rect x="76" y="6" width="66" height="80" fill="#fbfbf9" stroke="#5d6877"/>';
  if(k=='ikea')o+='<rect x="66" y="34" width="7" height="20" rx="3.5" fill="#fff" stroke="#3a3f47" stroke-width="1.3"/><rect x="77" y="34" width="7" height="20" rx="3.5" fill="#fff" stroke="#3a3f47" stroke-width="1.3"/>';
  else if(k=='f7717')o+='<rect x="64" y="31" width="9" height="26" rx="2.5" fill="#fff" stroke="#3a3f47" stroke-width="1.3"/><rect x="77" y="31" width="9" height="26" rx="2.5" fill="#fff" stroke="#3a3f47" stroke-width="1.3"/>';
  else o+='<text x="75" y="50" font-size="11" fill="#7a8494" text-anchor="middle">손잡이 없이</text>';
  return o+'</svg>';}
var SENT=false;function mk(){if(SENT)return;SENT=true;sketchup.apply();setTimeout(function(){SENT=false;},1500);}
document.addEventListener('keydown',function(e){if(e.target.tagName=='INPUT')return;if(e.key=='ArrowLeft'){sketchup.step(-1);e.preventDefault();}if(e.key=='ArrowRight'){sketchup.step(1);e.preventDefault();}if(e.key=='Enter'){e.preventDefault();if(!e.repeat)mk();}});
el('ep_l').onchange=function(){send({ep_l:el('ep_l').checked?'1':'0'});};el('ep_r').onchange=function(){send({ep_r:el('ep_r').checked?'1':'0'});};
setState(#{state(tool).to_json});
</script></body></html>
        HTML
      end

      def self.store(json, scope = 'closet')
        v = begin
          JSON.parse(json.to_s)
        rescue StandardError
          {}
        end
        Sketchup.write_default(DICT, 'ep_side', v['eps'].to_s) if %w[front back].include?(v['eps'].to_s)      # EP 를 문 뒤에 / 문짝과 맞춤 (모든 가구 공통 설정)
        if v['reset'].to_i == 1                                     # 초기화: 통 구성만 처음으로 (통 수 자동 · 반통 없음 · 통마다의 안쪽 구성 기본). 손잡이·몰딩·EP·띄움 같은 설정은 그대로
          if scope == 'vanity'
            Sketchup.write_default(DICT, 'vanity_mod', '{}')
          else
            pk = Closet.pk(scope)
            Sketchup.write_default(DICT, "#{pk}_mods", '[]'); Sketchup.write_default(DICT, "#{pk}_n", 0); Sketchup.write_default(DICT, "#{pk}_half", 'none')
            Sketchup.write_default(DICT, "#{pk}_hpos", -1); Sketchup.write_default(DICT, "#{pk}_manual", 0); Sketchup.write_default(DICT, "#{pk}_empty", 0)
            Sketchup.write_default(DICT, 'shoe_sn', 0) if scope == 'shoe'
          end
          return
        end
        if scope == 'shoe'
          Sketchup.write_default(DICT, 'shoe_mods', v['mods'].map { |m| Closet.shoe_fix(m) }.to_json.gsub('"', "'")) if v['mods'].is_a?(Array)
          Sketchup.write_default(DICT, 'closet_handle', v['handle'].to_s) if HANDLES.key?(v['handle'].to_s)
          Sketchup.write_default(DICT, 'shoe_mould', v['mould'].to_s) if MOULDS.key?(v['mould'].to_s)
          if HALVES.key?(v['half'].to_s)
            Sketchup.write_default(DICT, 'shoe_half', v['half'].to_s)
            Sketchup.write_default(DICT, 'shoe_hpos', -1)
          end
          Sketchup.write_default(DICT, 'shoe_hpos', v['hpos'].to_i) if v.key?('hpos')
          if v.key?('n')
            Sketchup.write_default(DICT, 'shoe_n', [[v['n'].to_i, 1].max, 12].min)
            Sketchup.write_default(DICT, 'shoe_manual', 1)
          end
          Closet.clear!('shoe') if v['empty'].to_i == 1
          %w[ep_l ep_r].each { |k| Sketchup.write_default(DICT, "shoe_#{k}", v[k].to_s) if %w[0 1].include?(v[k].to_s) }
          %w[float lf lo ch].each { |k| Sketchup.write_default(DICT, "shoe_#{k}", v[k].to_i == 1 ? 1 : 0) if v.key?(k) }
          Sketchup.write_default(DICT, 'shoe_sn', [[v['sn'].to_i, 0].max, 20].min) if v.key?('sn')
          { 'fh' => [80.0, 400.0], 'oz' => [450.0, 1400.0], 'oh' => [200.0, 600.0] }.each { |k, (lo, hi)| Sketchup.write_default(DICT, "shoe_#{k}", [[v[k].to_f, lo].max, hi].min) if v.key?(k) }
          return
        end
        if scope == 'vanity'
          Sketchup.write_default(DICT, 'vanity_mod', Closet.fix(v['mods'][0]).to_json.gsub('"', "'")) if v['mods'].is_a?(Array) && v['mods'][0]
          Sketchup.write_default(DICT, 'closet_handle', v['handle'].to_s) if HANDLES.key?(v['handle'].to_s)
          Sketchup.write_default(DICT, 'vanity_mould', v['mould'].to_s) if MOULDS.key?(v['mould'].to_s)
          %w[ep_l ep_r].each { |k| Sketchup.write_default(DICT, "vanity_#{k}", v[k].to_s) if %w[0 1].include?(v[k].to_s) }
          return
        end
        Sketchup.write_default(DICT, 'closet_mods', v['mods'].map { |m| Closet.fix(m) }.to_json.gsub('"', "'")) if v['mods'].is_a?(Array)
        Sketchup.write_default(DICT, 'closet_handle', v['handle'].to_s) if HANDLES.key?(v['handle'].to_s)
        Sketchup.write_default(DICT, 'closet_mould', v['mould'].to_s) if MOULDS.key?(v['mould'].to_s)
        if HALVES.key?(v['half'].to_s)
          Sketchup.write_default(DICT, 'closet_half', v['half'].to_s)
          Sketchup.write_default(DICT, 'closet_hpos', -1)          # 끝을 다시 고르면 끌어다 놓은 자리는 잊는다
        end
        Sketchup.write_default(DICT, 'closet_hpos', v['hpos'].to_i) if v.key?('hpos')
        if v.key?('n')                                              # 통을 고르고 Delete 로 뺐을 때
          Sketchup.write_default(DICT, 'closet_n', [[v['n'].to_i, 1].max, 12].min)
          Sketchup.write_default(DICT, 'closet_manual', 1)
        end
        Closet.clear!('closet') if v['empty'].to_i == 1                       # 마지막 통까지 뺐을 때
        %w[ep_l ep_r].each { |k| Sketchup.write_default(DICT, "closet_#{k}", v[k].to_s) if %w[0 1].include?(v[k].to_s) }
      end

      # 창을 닫았다 다시 띄우지 않고 주인(도구)만 바꾼다 — 박스를 고르거나 스페이스·만들기·취소 때 창이 깜빡이지 않게. 같은 탭일 때만
      def self.swap(tool)
        return false unless @dlg && @dlg.visible? && @tool && @tool.scope == tool.scope && DabinFurniture::Hub.owner == 'DabinFurnitureCloset3'
        DabinFurniture::Hub.adopt
        prep(tool)
        @tool = tool
        push(tool)
        true
      rescue StandardError
        false
      end

      def self.prep(tool)
        pk = Closet.pk(tool.scope)
        return if tool.ghost? || tool.scope == 'vanity'
        # 박스를 클릭했으면 '자동'을 누르지 않아도 가로에 맞춰 통을 채워서 바로 보여 준다 (빈 화면이었으면 그것도 푼다). 손으로 통 수를 정해 둔 것은 그대로
        if Sketchup.read_default(DICT, "#{pk}_empty", 0).to_i == 1
          Sketchup.write_default(DICT, "#{pk}_empty", 0)
          Sketchup.write_default(DICT, "#{pk}_manual", 0)
          Sketchup.write_default(DICT, "#{pk}_n", 0)
        elsif Sketchup.read_default(DICT, "#{pk}_manual", 0).to_i != 1
          Sketchup.write_default(DICT, "#{pk}_n", 0)
        end
      end

      def self.show(tool)
        close
        prep(tool)
        @tool = tool
        @dlg = DabinFurniture::Hub.dialog(dialog_title: '가구', preferences_key: 'DabinFurnitureCloset3', width: 730, height: 990, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('change') do |_ctx, json|
          store(json, @tool.scope)
          @tool.changed
        end
        dlg.add_action_callback('tab') { |_ctx, t| DabinFurniture::Hub.switch(t) }
        dlg.add_action_callback('space') { |_ctx| DabinFurniture::Hub.space }      # 설정창에서 스페이스를 눌러도 선택 도구로 간다
        dlg.add_action_callback('step') { |_ctx, by| @tool.step(by.to_i) }
        dlg.add_action_callback('auto') do |_ctx|
          pk = Closet.pk(@tool.scope)
          Sketchup.write_default(DICT, "#{pk}_n", 0)
          Sketchup.write_default(DICT, "#{pk}_empty", 0)
          Sketchup.write_default(DICT, "#{pk}_manual", 0)
          @tool.changed
        end
        dlg.add_action_callback('doors') do |_ctx|
          Closet.toggle_doors(@tool)
          push(@tool)
        end
        dlg.add_action_callback('apply') { |_ctx| @tool.commit }
        dlg.add_action_callback('cancel') { |_ctx| @tool.cancel }
        dlg.set_html(html(tool))
        dlg.set_on_closed { @tool.closed }
        DabinFurniture::Hub.present(dlg)
      end
    end
  end
end

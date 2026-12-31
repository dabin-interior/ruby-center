# encoding: UTF-8
# 다빈 조명: 설정창에서 조명(다운라이트)과 크기(2·3·4·6인치)를 고른 뒤 천장에 마우스를 올리면
# 미리보기와 사방 남는 치수가 나오고, 클릭하면 천장에 타공(개구부)을 내고 조명을 넣는다.
# 조명은 천장 그룹과 따로 된 컴포넌트로 들어간다 (같은 크기는 같은 컴포넌트를 다시 쓴다).
require 'sketchup.rb'
require 'base64'

module DabinLight
  DICT = 'DabinLight' unless defined?(DICT)
  MM = 1.0 / 25.4 unless defined?(MM)

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  # 호른형 COB 다운라이트(확산형) 치수 (mm). 2·3인치는 시중 제품 기준, 4·6인치는 같은 비례로 키운 값
  #   hole 타공 지름 / flange_r 테 반지름 / flange_t 테 두께(천장 아래로 나오는 높이)
  #   mouth_r 호른 입구 / throat_r·throat_z 호른 목(확산 커버 자리) / can_r·can_h 몸통 / top_r·top_z 몸통 윗면 / sink_r·sink_top 뒷캡
  def self.specs
    { '2' => { hole: 55.0, flange_r: 32.5, flange_t: 1.6, mouth_r: 27.0, throat_r: 11.0, throat_z: 22.0,
               can_r: 26.5, can_h: 10.0, top_r: 16.0, top_z: 26.0, sink_r: 16.5, sink_top: 41.4 },
      '3' => { hole: 75.0, flange_r: 42.5, flange_t: 1.8, mouth_r: 36.0, throat_r: 15.0, throat_z: 24.0,
               can_r: 36.5, can_h: 10.0, top_r: 21.0, top_z: 28.0, sink_r: 22.0, sink_top: 43.2 },
      '4' => { hole: 100.0, flange_r: 56.5, flange_t: 1.8, mouth_r: 48.0, throat_r: 20.0, throat_z: 30.0,
               can_r: 49.0, can_h: 12.0, top_r: 28.0, top_z: 35.0, sink_r: 29.0, sink_top: 52.0 },
      '6' => { hole: 150.0, flange_r: 83.0, flange_t: 2.0, mouth_r: 72.0, throat_r: 30.0, throat_z: 42.0,
               can_r: 74.0, can_h: 14.0, top_r: 42.0, top_z: 48.0, sink_r: 43.0, sink_top: 68.0 } }
  end

  def self.sizes
    specs
  end

  def self.size
    v = Sketchup.read_default(DICT, 'size', '2').to_s
    specs.key?(v) ? v : '2'
  end

  def self.spec
    specs[size]
  end

  # 색온도: 넣는 조명에 적어 둔다 (제안서의 조명 수량표에 나온다). 모양은 바뀌지 않는다
  require 'json'
  TEMPS = { 'warm' => '전구색 3000K', 'soft' => '온백색 3500K', 'neutral' => '주백색 4000K', 'cool' => '주광색 6500K' }.freeze unless defined?(TEMPS)
  TEMP_KINDS = %w[down multi edge line rail pend].freeze unless defined?(TEMP_KINDS)
  # 다운라이트 배광: 확산형(유백 커버 · 넓게 퍼짐) / 집중형(COB 칩이 보이는 깊은 반사판 · 좁게 모임)
  BEAMS = { 'wide' => '확산형', 'spot' => '집중형' }.freeze unless defined?(BEAMS)

  def self.beam
    v = Sketchup.read_default(DICT, 'beam', 'wide').to_s
    BEAMS.key?(v) ? v : 'wide'
  end

  def self.temp
    v = Sketchup.read_default(DICT, 'temp', 'neutral').to_s
    TEMPS.key?(v) ? v : 'neutral'
  end

  # 색상: 'white' / 'black'
  def self.color
    v = Sketchup.read_default(DICT, 'color', 'white').to_s
    %w[white black].include?(v) ? v : 'white'
  end

  def self.hole
    spec[:hole]
  end

  # 테가 타공 밖으로 나온 폭
  def self.trim
    spec[:flange_r] - spec[:hole] / 2.0
  end

  # 종류: 'down'(호른형 다운라이트) / 'fan'(실링팬) / 'ac'(시스템에어컨) / 'edge'(엣지등: 발코니등·방등·거실등)
  def self.kind
    v = Sketchup.read_default(DICT, 'kind', 'down').to_s
    %w[down fan ac edge multi clock faucet line rail pend equip].include?(v) ? v : 'down'
  end

  # 라인조명 · 마그네틱 조명: 천장에 그은 선을 고른 뒤 버튼을 누르면 그 선을 중심으로 생긴다 (PathLight)
  #   line_color / rail_color = 프레임·레일 색 (white / black)
  #   rail_mod = 레일에 붙는 모듈 (spot,grill,bar 중 여러 개를 쉼표로 — 차례로 번갈아 단다 / none 레일만) · rail_gap = 모듈 중심 간격
  def self.line_color; Sketchup.read_default(DICT, 'line_color', 'white').to_s == 'black' ? 'black' : 'white'; end
  def self.rail_color; Sketchup.read_default(DICT, 'rail_color', 'black').to_s == 'white' ? 'white' : 'black'; end

  def self.rail_mod
    v = rail_mods
    v.empty? ? 'none' : v.join(',')
  end

  # 레일에 다는 모듈 종류 (여러 개 고르면 레일을 따라 차례로 번갈아 단다). 비어 있으면 레일만
  def self.rail_mods
    v = Sketchup.read_default(DICT, 'rail_mod', 'spot').to_s
    v.split(',').map(&:strip).select { |k| %w[spot grill bar].include?(k) }.uniq
  end

  # 폭 (mm): 라인조명 = 날개 포함 보이는 폭 (빛 나오는 폭 = 폭 - 16), 마그네틱 = 레일 바깥 폭 (홈 = 폭 - 6)
  def self.line_w
    v = Sketchup.read_default(DICT, 'line_w', 40.0).to_f
    v >= 20.0 && v <= 150.0 ? v : 40.0
  end

  def self.rail_w
    v = Sketchup.read_default(DICT, 'rail_w', 26.0).to_f
    v >= 16.0 && v <= 70.0 ? v : 26.0
  end

  def self.rail_gap
    v = Sketchup.read_default(DICT, 'rail_gap', 400.0).to_f
    v >= 60.0 && v <= 5000.0 ? v : 400.0
  end

  # 주방수전 (상판 위에 놓는다. 원점 = 베이스 바닥 중심, 싱크 쪽 = -y). 모양은 faucet_*.json
  #   base = 베이스 바닥 [x0, x1, y0, y1] 또는 반지름 / sx·sy = 토수관이 서는 자리 / reach = 물 떨어지는 자리의 y / head = 헤드 반폭 [x, y]
  def self.faucet_specs
    { 'ta253' => { name: 'DOT TA253(MS)', short: 'TA253(MS) 컵세척', h: 425.0, reach: 216.1, r: 26.0, sx: 0.0, sy: 0.0, yh: -216.1, head: [16.6, 18.5],
                   extra: [[:circle, -78.0, 0.0, 54.0], [:rect, 18.0, 68.0, -21.0, 21.0]] },
      'r4' => { name: 'VIVANT R4(BS)', short: 'R4(BS) 폭포수', h: 430.0, reach: 235.0, base: [-120.0, 120.0, -45.5, 45.5], sx: 38.0, sy: 11.5, yh: -223.5, head: [14.0, 20.0],
                extra: [[:rect, 121.0, 143.0, -88.0, 9.0]] } }
  end

  def self.faucet_model
    v = Sketchup.read_default(DICT, 'faucet_model', 'ta253').to_s
    faucet_specs.key?(v) ? v : 'ta253'
  end

  def self.faucet_rot
    v = Sketchup.read_default(DICT, 'faucet_rot', 0).to_i
    [0, 90, 180, 270].include?(v) ? v : 0
  end

  # 묶음 배치 (다운라이트·멀티 매입등): 천장(우물 안) 네 귀퉁이에 몇 개씩 한 번에 넣는다
  #   batch_n 한 곳에 몇 개 / batch_gap 조명 중심 간격. 자리는 마우스로 잡는다: 마우스 자리 = 가장 가까운 귀퉁이 묶음의 첫 조명,
  #   그 조명에서 천장 끝까지의 거리(가로·세로)를 나머지 세 귀퉁이에 그대로 옮긴다
  # 배치 방식: 0 하나씩 / 1 네 귀퉁이 묶음 (가이드선 교차점에 대면 그 중심 기준으로 대칭) / 2 일자 (마우스 자리에서 한쪽으로만, Tab 으로 방향)
  def self.batch_mode
    return 0 unless %w[down multi].include?(kind)
    v = Sketchup.read_default(DICT, 'batch', 0).to_i
    [1, 2].include?(v) ? v : 0
  end

  def self.batch?
    batch_mode > 0
  end

  # 개수: 묶음은 한 곳에 몇 개(1~6), 일자는 한 줄에 몇 개(1~12)
  def self.batch_n
    if batch_mode == 2
      [[Sketchup.read_default(DICT, 'line_n', 4).to_i, 1].max, 12].min
    else
      [[Sketchup.read_default(DICT, 'batch_n', 3).to_i, 1].max, 6].min
    end
  end

  def self.batch_num(key, dflt)
    v = Sketchup.read_default(DICT, key, dflt).to_f
    v >= 30.0 && v <= 5000.0 ? v : dflt
  end

  # 조명 중심 간격 (묶음과 일자는 따로 기억한다). 넣을 때 방향키로 바꾼다
  def self.batch_gap
    batch_mode == 2 ? batch_num('line_gap', 600.0) : batch_num('batch_gap', 120.0)
  end

  def self.set_batch_gap(v)
    Sketchup.write_default(DICT, batch_mode == 2 ? 'line_gap' : 'batch_gap', [[v.to_f, 30.0].max, 5000.0].min)
  end

  # 귀퉁이 묶음을 가이드선 중심(가이드선 교차점)에 붙였을 때, 중심에서 각 묶음 가운데까지의 거리. 방향키로 벌리고 줄인다
  def self.batch_spread
    batch_num('batch_spread', 600.0)
  end

  def self.set_batch_spread(v)
    Sketchup.write_default(DICT, 'batch_spread', [[v.to_f, 30.0].max, 5000.0].min)
  end

  # 일자 배치가 늘어나는 쪽: 0 = +x(오른쪽) · 1 = +y(뒤) · 2 = -x(왼쪽) · 3 = -y(앞). Tab 으로 돌린다
  def self.line_dir
    v = Sketchup.read_default(DICT, 'line_dir', 0).to_i
    (0..3).cover?(v) ? v : 0
  end

  # 줄 방향: 'x' / 'y' (다운라이트는 Tab 으로 바꾼다. 멀티 매입등은 긴 쪽 방향을 따른다)
  def self.batch_dir
    return multi_rot == 90 ? 'y' : 'x' if kind == 'multi'
    Sketchup.read_default(DICT, 'batch_dir', 'x').to_s == 'y' ? 'y' : 'x'
  end

  # 사각 멀티 매입등 (화이트 프레임 + 블랙 안티글레어 셀). 모양은 multi_*.json 에 들어 있다
  #   w·d = 프레임 겉 크기 / n = 구 수 / hw·hd = 천장 타공 / lip = 천장 아래로 나오는 두께 / up = 천장 속으로 들어가는 높이
  def self.multi_specs
    { 'm6' => { name: '사각 멀티 매입등 6구', short: '6구', w: 182.0, d: 56.0, n: 6, hw: 174.0, hd: 46.0, lip: 2.4, up: 22.0 },
      'm10' => { name: '사각 멀티 매입등 10구', short: '10구', w: 293.0, d: 56.0, n: 10, hw: 285.0, hd: 46.0, lip: 2.4, up: 22.0 } }
  end

  def self.multi_model
    v = Sketchup.read_default(DICT, 'multi_model', 'm10').to_s
    multi_specs.key?(v) ? v : 'm10'
  end

  # 멀티 매입등 놓는 방향 (0 또는 90)
  def self.multi_rot
    Sketchup.read_default(DICT, 'multi_rot', 0).to_i == 90 ? 90 : 0
  end

  def self.multi_half
    sp = multi_specs[multi_model]
    multi_rot == 90 ? [sp[:d] / 2.0, sp[:w] / 2.0] : [sp[:w] / 2.0, sp[:d] / 2.0]
  end

  # 식탁등 (천장에 매달리는 펜던트). 모양은 pend_*.json (다른 채팅에서 만든 소스 그대로), 나뭇결은 같은 폴더의 jpg
  #   w·d = 위에서 본 가로·세로 (둥근 등은 r) / h = 천장에서 맨 아래까지
  def self.pend_specs
    { 'vnd_oak' => { name: '우드 벤다 900 펜던트 식탁등 오크', short: '우드 벤다 900 오크', w: 900.0, d: 50.0, h: 800.0, file: 'pend_vnd_oak.json' },
      'vnd_walnut' => { name: '우드 벤다 900 펜던트 식탁등 월넛', short: '우드 벤다 900 월넛', w: 900.0, d: 50.0, h: 800.0, file: 'pend_vnd_walnut.json' },
      'melin' => { name: '멜린우드 1등 펜던트 B타입', short: '멜린우드 1등 B타입', r: 127.5, h: 827.5, file: 'pend_melin.json' },
      'coty' => { name: '코티 LED 펜던트 30W', short: '코티 LED 30W', w: 950.0, d: 100.0, h: 800.0, file: 'pend_coty.json' } }
  end

  def self.pend_model
    v = Sketchup.read_default(DICT, 'pend_model', 'vnd_oak').to_s
    pend_specs.key?(v) ? v : 'vnd_oak'
  end

  # 식탁등 놓는 방향 (긴 등만: 0 또는 90, Tab)
  def self.pend_rot
    Sketchup.read_default(DICT, 'pend_rot', 0).to_i == 90 ? 90 : 0
  end

  def self.pend_half
    sp = pend_specs[pend_model]
    return [sp[:r], sp[:r]] if sp[:r]
    pend_rot == 90 ? [sp[:d] / 2.0, sp[:w] / 2.0] : [sp[:w] / 2.0, sp[:d] / 2.0]
  end

  # 엣지등 (천장에 붙이는 직부등). 모양은 edge_*.json 에 들어 있다
  #   r = 둥근 등의 반지름 / w·d = 네모 등의 전체 가로·세로 / h = 천장 아래로 내려오는 두께 / n·pw·gap = 판 개수·판 하나의 폭·판 사이 틈
  def self.edge_light_specs
    { 'bal8' => { name: '8인치 원형 발코니등', short: '발코니등 8인치', r: 100.0, h: 30.0 },
      'bal10' => { name: '10인치 원형 발코니등', short: '발코니등 10인치', r: 125.0, h: 32.0 },
      'room' => { name: '슬림 엣지 방등 540', short: '방등 540', w: 540.0, d: 540.0, h: 55.0, n: 1, pw: 540.0, gap: 0.0 },
      'living' => { name: '직사각 3등 거실등 1300', short: '거실등 3등', w: 1299.0, d: 650.0, h: 60.0, n: 3, pw: 425.0, gap: 12.0 } }
  end

  # 천장설비 (조명이 아닌 천장 부착물: 환기 디퓨저 · 스프링클러 · 스피커). 엣지등처럼 천장면에 붙인다 (타공 없음). 모양은 equip_*.json
  def self.equip_specs
    { 'dgs100d' => { name: '힘펠 디퓨져 DGS-100D', short: '디퓨저', r: 84.0, h: 23.0 },
      'flush' => { name: '플러쉬 스프링클러 헤드 아파트용', short: '스프링클러', r: 38.0, h: 14.3 },
      'speaker230' => { name: '삼미 원형 천장 스피커 230', short: '스피커', r: 115.0, h: 11.0 },
      # 환풍기: 모양은 소스 파일(equip_nova.skp, 원점 = 천장면의 판넬 중심)을 그대로 불러온다
      'hz2' => { name: '힘펠 휴젠트 2', short: '휴젠트 2', w: 477.0, d: 313.0, h: 31.8, n: 1, pw: 477.0, gap: 0.0, skp: 'equip_hz2.skp' },
      'nova' => { name: '힘펠 복합 환풍기 휴젠뜨 노바 FHD2-C150P', short: '휴젠뜨 노바', w: 485.0, d: 334.0, h: 32.5, n: 1, pw: 485.0, gap: 0.0, skp: 'equip_nova.skp' },
      'tioram' => { name: '티오람 미니 HMF-J300-01', short: '티오람 미니', w: 300.0, d: 300.0, h: 18.0, n: 1, pw: 300.0, gap: 0.0, skp: 'equip_tioram.skp' } }
  end

  def self.equip_model
    v = Sketchup.read_default(DICT, 'equip_model', 'dgs100d').to_s
    equip_specs.key?(v) ? v : 'dgs100d'
  end

  def self.equip?; kind == 'equip'; end
  def self.edgelike?; %w[edge equip].include?(kind); end

  # 지금 고른 종류가 천장설비면 천장설비 목록, 아니면 엣지등 목록
  def self.edge_specs
    equip? ? equip_specs : edge_light_specs
  end

  def self.edge_model
    return equip_model if equip?
    v = Sketchup.read_default(DICT, 'edge_model', 'room').to_s
    edge_light_specs.key?(v) ? v : 'room'
  end

  # 엣지등 놓는 방향 (네모 등만: 0 또는 90)
  def self.edge_rot
    Sketchup.read_default(DICT, 'edge_rot', 0).to_i == 90 ? 90 : 0
  end

  # 놓인 방향대로의 반폭 [x, y] (mm)
  def self.edge_half
    sp = edge_specs[edge_model]
    return [sp[:r], sp[:r]] if sp[:r]
    edge_rot == 90 ? [sp[:d] / 2.0, sp[:w] / 2.0] : [sp[:w] / 2.0, sp[:d] / 2.0]
  end

  # 시스템에어컨 (주거용 1Way 천장형). 모양은 ac_*.json 에 들어 있다. w·d = 판넬 가로·세로, t = 천장 아래로 내려오는 두께
  def self.ac_specs
    { 'lg_l' => { name: 'LG 휘센 1Way 거실용', short: 'LG 거실용', w: 1480.0, d: 500.0, t: 30.0, bw: 1180.0, bd: 450.0, bh: 132.0, brand: 'lg' },
      'lg_r' => { name: 'LG 휘센 1Way 방용', short: 'LG 방용', w: 1200.0, d: 500.0, t: 30.0, bw: 860.0, bd: 450.0, bh: 132.0, brand: 'lg' },
      'ss_l' => { name: '삼성 무풍 1Way 거실용', short: '삼성 거실용', w: 1410.0, d: 500.0, t: 32.0, bw: 1200.0, bd: 450.0, bh: 138.0, brand: 'ss' },
      'ss_r' => { name: '삼성 무풍 1Way 방용', short: '삼성 방용', w: 960.0, d: 420.0, t: 28.0, bw: 760.0, bd: 360.0, bh: 135.0, brand: 'ss' } }
  end

  def self.ac_model
    v = Sketchup.read_default(DICT, 'ac_model', 'lg_l').to_s
    ac_specs.key?(v) ? v : 'lg_l'
  end

  # 시스템에어컨 놓는 방향 (0·180 = 긴 쪽이 가로, 90·270 = 세로. 바람 나오는 쪽이 90도씩 돈다)
  def self.ac_rot
    v = Sketchup.read_default(DICT, 'ac_rot', 0).to_i
    [0, 90, 180, 270].include?(v) ? v : 0
  end

  # 놓인 방향대로의 판넬 반폭 [x, y] (mm)
  def self.ac_half
    sp = ac_specs[ac_model]
    ac_rot % 180 == 90 ? [sp[:d] / 2.0, sp[:w] / 2.0] : [sp[:w] / 2.0, sp[:d] / 2.0]
  end

  # 실링팬: 로슬러 프라임1 R타입 사진을 보고 맞춘 모양 (원통 몸통 + 둥근 허브 + 넓은 날개 3장, 날개 끝이 위로 올라감, 높이 170)
  #   tip 날개 끝 반지름 / root 날개가 시작하는 반지름(허브 속) / c0·cm 날개 폭(시작·가장 넓은 곳) / rise 날개 끝이 올라간 높이 / back 끝이 뒤로 젖혀진 정도
  def self.fan_specs
    { '52' => { name: '거실용 52인치', tip: 660.0, root: 40.0, c0: 84.0, cm: 162.0, rise: 62.0, back: 1.0, height: 170.0 },
      '42' => { name: '방용 42인치', tip: 535.0, root: 40.0, c0: 84.0, cm: 142.0, rise: 50.0, back: 0.8, height: 170.0 } }
  end

  def self.fan_size
    v = Sketchup.read_default(DICT, 'fan_size', '52').to_s
    fan_specs.key?(v) ? v : '52'
  end

  # 실링팬 색: 몸통-날개
  def self.fan_colors
    { 'ww' => ['화이트-화이트', [248, 248, 246], [246, 246, 243]],
      'wa' => ['화이트-애쉬', [248, 248, 246], [216, 198, 170]],
      'wn' => ['화이트-월넛', [248, 248, 246], [112, 78, 54]],
      'bb' => ['블랙-블랙', [32, 32, 34], [38, 38, 40]] }
  end

  def self.fan_color
    v = Sketchup.read_default(DICT, 'fan_color', 'wn').to_s
    fan_colors.key?(v) ? v : 'wn'
  end

  # 몸통 단면 [[반지름, 높이], ...]: 천장에 붙는 원통. 높이 0 = 천장면
  def self.fan_body_profile
    [[0.0, 0.0], [88.0, 0.0], [88.0, -104.0], [86.0, -109.0], [81.0, -112.0], [0.0, -112.0]]
  end

  # 원통과 허브 사이의 어두운 띠
  def self.fan_ring_profile
    [[0.0, -112.0], [80.0, -112.0], [80.0, -120.0], [0.0, -120.0]]
  end

  # 돌아가는 허브 (날개가 붙는 둥근 받침). 맨 아래가 -170
  def self.fan_hub_profile
    [[0.0, -120.0], [90.0, -120.0], [98.0, -123.0], [101.0, -130.0], [101.0, -143.0], [96.0, -153.0],
     [82.0, -162.0], [56.0, -168.0], [0.0, -170.0]]
  end

  FAN_BLADE_Z = -139.0 unless defined?(FAN_BLADE_Z)
  FAN_STATIONS = 26 unless defined?(FAN_STATIONS)

  # 날개 한 장을 뿌리에서 끝까지 잘라 본 단면들. 각 단면 = 점 6개 [앞전, 윗면 2, 뒷전, 아랫면 2] (mm, 3D)
  # 프로펠러처럼 뿌리는 많이 기울고 끝으로 갈수록 눕는다. 가운데가 가장 넓고 끝은 가늘며 위로 휘어 올라간다
  def self.fan_blade_sections(sp)
    len = sp[:tip] - sp[:root]
    (0..FAN_STATIONS).map do |i|
      t = i.to_f / FAN_STATIONS
      t = 1.0 - (1.0 - t)**1.6 * 1.0 if i > FAN_STATIONS - 8          # 끝쪽은 촘촘하게 (둥근 끝)
      t = [[t, 0.0].max, 1.0].min
      chord = if t < 0.38
                sp[:c0] + (sp[:cm] - sp[:c0]) * Math.sin(Math::PI / 2 * t / 0.38)
              else
                k = (t - 0.38) / 0.62
                sp[:cm] * (1.0 - k**2.2)**0.6
              end
      chord = 0.0 if i == FAN_STATIONS
      u = sp[:root] + len * t
      # 가운데 줄: 중간은 살짝 앞으로, 끝은 살짝 뒤로 (넓은 잎 모양, 끝은 둥글다)
      mid = (14.0 * Math.sin(Math::PI * t) - 46.0 * t * t) * sp[:back]
      z = FAN_BLADE_Z + sp[:rise] * t**2.3
      pitch = (13.0 - 8.0 * t**0.8) * Math::PI / 180.0
      thick = 12.0 - 9.0 * t**0.7
      c = Math.cos(pitch); sn = Math.sin(pitch)
      # 단면 안의 자리 (앞전 +, 뒷전 -), 두께 방향 w
      [[0.52, 0.0], [0.2, 0.5], [-0.22, 0.42], [-0.48, 0.0], [-0.22, -0.42], [0.2, -0.5]].map do |a, w|
        x = a * chord; y = w * thick * (chord > 0 ? 1.0 : 0.0)
        [u, mid + x * c - y * sn, z + x * sn + y * c]
      end
    end
  end

  # 위에서 본 날개 윤곽 [[u, v], ...] (앞전을 따라 끝까지, 뒷전을 따라 되돌아옴)
  def self.fan_blade_outline(sp)
    sec = fan_blade_sections(sp)
    sec.map { |q| [q[0][0], q[0][1]] } + sec[0...-1].reverse.map { |q| [q[3][0], q[3][1]] }
  end

  def self.label
    return '매입 라인조명 30' if kind == 'line'
    return '마그네틱 레일 조명 20' if kind == 'rail'
    if kind == 'faucet'
      sp = faucet_specs[faucet_model]
      "#{sp[:name]} 높이 #{sp[:h].round} · 토수 거리 #{sp[:reach].round}"
    elsif kind == 'clock'
      '아이렌 LED 시계 벽등 Φ250 × 300'
    elsif kind == 'multi'
      sp = multi_specs[multi_model]
      "#{sp[:name]} #{sp[:w].round}×#{sp[:d].round} · 타공 #{sp[:hw].round}×#{sp[:hd].round}"
    elsif kind == 'pend'
      sp = pend_specs[pend_model]
      size = sp[:r] ? "Φ#{(sp[:r] * 2).round}" : "#{sp[:w].round}×#{sp[:d].round}"
      "식탁등 #{sp[:name]} #{size} · 천장에서 #{sp[:h].round}"
    elsif edgelike?
      sp = edge_specs[edge_model]
      size = sp[:r] ? "Φ#{(sp[:r] * 2).round} × #{sp[:h].round}" : "#{sp[:w].round}×#{sp[:d].round}×#{sp[:h].round}"
      "#{sp[:name]} #{size}"
    elsif kind == 'ac'
      sp = ac_specs[ac_model]
      "시스템에어컨 #{sp[:name]} #{sp[:w].round}×#{sp[:d].round} · #{ac_rot % 180 == 90 ? '세로' : '가로'} #{ac_rot}도"
    elsif kind == 'fan'
      sp = fan_specs[fan_size]
      "실링팬 #{sp[:name]} Φ#{(sp[:tip] * 2).round} · #{fan_colors[fan_color][0]}"
    else
      "호른형 다운라이트 #{self.size}인치 #{BEAMS[beam]} #{color == 'black' ? '블랙' : '화이트'} · 타공 Φ#{hole.round} · 외경 Φ#{(spec[:flange_r] * 2).round}"
    end
  end

  # 쏘아 보기: 도면 그림(이미지)과 이미 넣은 조명은 건너뛰고, 그룹을 열어 둔 상태면 그 그룹 안의 것만 맞춘다
  def self.ray(model, org, dir, skip_own = true, only_open = true)
    ap = only_open ? (model.active_path || []) : []
    o = org
    40.times do
      r = model.raytest([o, dir], !see_hidden?)
      return nil unless r
      path = r[1] || []
      bad = path.any? { |e| e.is_a?(Sketchup::Image) }
      bad ||= skip_own && path.any? { |e| e.respond_to?(:get_attribute) && e.get_attribute(DICT, 'light') }
      bad ||= !ap.empty? && path[0, ap.size] != ap
      return r unless bad
      o = r[0].offset(dir, 0.5 * MM)
    end
    nil
  end

  # 위에서 내려다보며 넣을 때(천장 보기를 켜지 않은 평면 화면)는 꺼 둔 천장도 맞춘다
  def self.see_hidden=(v)
    @see_hidden = v ? true : false
  end

  def self.see_hidden?
    @see_hidden == true
  end

  # 위에서 내려다보는 화면에서 마우스 아래의 천장 면을 찾는다 (천장 태그가 꺼져 있어도 찾는다).
  #   이름이나 태그에 '천장' 이 들어간 묶음의 수평 면을 먼저 잡고, 그런 것이 없으면 아래에 방(1m 이상 빈 곳)이 있는 첫 수평 면을 잡는다
  def self.ceiling_from_above(model, org, dir)
    ap = model.active_path || []
    o = org
    first = nil
    last_named = nil
    tagged = model.layers.any? { |l| l.name.to_s.include?('천장') }
    60.times do
      r = model.raytest([o, dir], false)
      break unless r
      path = r[1] || []
      o = r[0].offset(dir, 0.5 * MM)
      f = path.last
      next unless f.is_a?(Sketchup::Face)
      next if path.any? { |e| e.is_a?(Sketchup::Image) || (e.respond_to?(:get_attribute) && e.get_attribute(DICT, 'light')) }
      next if !ap.empty? && path[0, ap.size] != ap
      tr = Geom::Transformation.new
      path[0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
      n = f.normal.transform(tr)
      len = n.length.to_f
      next if len < 1.0e-9 || (n.z.to_f / len).abs < 0.95
      named = path.any? do |e|
        [(e.respond_to?(:name) ? e.name.to_s : ''), (e.respond_to?(:layer) && e.layer ? e.layer.name.to_s : '')].any? { |t| t.include?('천장') }
      end
      # 천장에 두께가 있으면 위에서는 윗면이 먼저 걸린다. 조명은 방 쪽 면(바로 아래가 1m 이상 빈 면)에 달아야 하므로 그런 면만 잡는다
      b = ray(model, r[0].offset(Geom::Vector3d.new(0, 0, -1), 1.0 * MM), Geom::Vector3d.new(0, 0, -1), true, false)
      # 천장 묶음 자신의 다른 면(두꺼운 천장의 속)이 아래에 걸린 것은 방이 아니다 — 천장이 1m 보다 두꺼워도 윗면이 아니라 아랫면을 잡는다
      cont = path[-2]
      slab = cont && [(cont.respond_to?(:name) ? cont.name.to_s : ''), (cont.respond_to?(:layer) && cont.layer ? cont.layer.name.to_s : '')].any? { |t| t.include?('천장') }
      inside = slab && b && (b[1] || [])[0...-1] == path[0...-1]
      room = b && !inside && (r[0].z.to_f - b[0].z.to_f) >= 1000.0 * MM
      # 가구의 '천장 EP' 처럼 이름에만 천장이 들어간 가구 부재는 천장이 아니다
      named = false if path.any? { |e| (e.respond_to?(:name) && e.name.to_s.include?('EP')) || (e.respond_to?(:layer) && e.layer && e.layer.name.to_s.include?('가구')) }
      if named
        return r if room
        last_named = r
        next
      end
      next if first || tagged          # '천장' 태그가 있는 모델에서는 그 천장만 잡는다 (벽 윗면 같은 곳에 놓이지 않게)
      next if path.any? { |e| e.respond_to?(:name) && e.name.to_s =~ /벽|바닥|타일|가구/ }
      first = r if room
    end
    first || last_named
  rescue StandardError => e
    log("위에서 천장 찾기 오류: #{e.class}: #{e.message}")
    nil
  end

  def self.segs(hole_mm)
    hole_mm <= 80.0 ? 24 : 36
  end

  # 원 둘레의 점 (mm, 중심 0,0)
  def self.circle(rad, n)
    (0...n).map { |i| a = 2.0 * Math::PI * i / n; [rad * Math.cos(a), rad * Math.sin(a)] }
  end

  # ---------------------------------------------------------------
  # 만들기
  # ---------------------------------------------------------------
  # 선을 따라가는 조명 (라인조명 · 마그네틱 레일). 고른 선(천장에 그은 선)이 조명의 중심선이 된다.
  #   - 선은 한 줄로 이어져 있어야 한다 (꺾여도 되고, ㅁ자로 닫혀도 된다). 꺾이는 곳은 45도로 맞물린다
  #   - 조명은 천장 면에 붙는다 (천장 아래로 1.2mm). 천장은 뚫지 않는다
  #   - 넣은 뒤 그 선은 지운다 (다른 면의 테두리로 쓰이는 선은 그대로 둔다)
  module PathLight
    LINE_HALF = 20.0      # 라인조명: 보이는 폭 40 (날개 포함), 빛나는 폭 24
    RAIL_HALF = 13.0      # 마그네틱 레일 기본: 보이는 폭 26, 홈 20 (설정창의 폭으로 바뀐다 → rail_half)
    def self.rail_half; DabinLight.rail_w / 2.0; end

    def self.fail(msg)
      raise ArgumentError, msg
    end

    # 고른 선 → 이어진 점 목록 [모델 좌표 점들, 닫혔는지, 선들]
    def self.chain(model)
      edges = model.selection.grep(Sketchup::Edge)
      fail("천장에 선을 긋고, 그 선을 고른(선택한) 다음 다시 눌러 주세요.\n(선 도구로 조명이 지나갈 자리를 그으면 됩니다. 꺾여도 됩니다.)") if edges.empty?
      tr = model.edit_transform
      key = lambda { |q| [(q.x.to_f * 254.0).round, (q.y.to_f * 254.0).round, (q.z.to_f * 254.0).round] }
      adj = Hash.new { |h, k| h[k] = [] }
      pos = {}
      edges.each do |e|
        a = e.start.position.transform(tr); b = e.end.position.transform(tr)
        ka = key.call(a); kb = key.call(b)
        next if ka == kb
        pos[ka] = a; pos[kb] = b
        adj[ka] << kb unless adj[ka].include?(kb)
        adj[kb] << ka unless adj[kb].include?(ka)
      end
      fail('고른 선이 너무 짧습니다.') if adj.size < 2
      fail('고른 선이 갈라져 있습니다. 한 줄로 이어진 선만 골라 주세요.') if adj.values.any? { |v| v.size > 2 }
      ends = adj.keys.select { |k| adj[k].size == 1 }
      fail('고른 선이 여러 줄로 떨어져 있습니다. 한 줄로 이어진 선만 골라 주세요.') unless ends.size == 2 || ends.empty?
      closed = ends.empty?
      start = ends.first || adj.keys.first
      order = [start]; prev = nil; cur = start
      while order.size <= adj.size
        nxt = adj[cur].find { |k| k != prev }
        break if nxt.nil? || nxt == start
        order << nxt
        prev = cur; cur = nxt
      end
      fail('고른 선이 여러 줄로 떨어져 있습니다. 한 줄로 이어진 선만 골라 주세요.') unless order.size == adj.size
      pts = order.map { |k| pos[k] }
      zs = pts.map { |q| q.z.to_f }
      fail('선이 수평이 아닙니다. 천장 면에 그은 선(높이가 같은 선)을 골라 주세요.') if zs.max - zs.min > 1.0 * MM
      # 일직선 위의 중간 점은 뺀다 (선이 도중에 끊겨 있어도 한 구간으로 본다)
      out = []
      n = pts.size
      n.times do |i|
        a = pts[(i - 1) % n]; b = pts[i]; c = pts[(i + 1) % n]
        if !closed && (i.zero? || i == n - 1)
          out << b
          next
        end
        u = b - a; v = c - b
        next if u.length.to_f < 0.1 * MM
        cr = (u.x * v.y - u.y * v.x) / (u.length.to_f * [v.length.to_f, 1.0e-9].max)
        out << b if cr.abs > 0.002 || (u % v) < 0
      end
      fail('고른 선이 너무 짧습니다.') if out.size < 2
      closed = false if closed && out.size < 3
      [out, closed, edges]
    end

    # 점 목록(2차원 [x, y], mm)과 닫힘 여부로 꺾이는 곳 계산을 해 주는 도우미
    class Path
      attr_reader :pts, :closed

      def initialize(pts, closed)
        @pts = pts; @closed = closed
        n = pts.size
        @dirs = (0...(closed ? n : n - 1)).map do |i|
          a = pts[i]; b = pts[(i + 1) % n]
          l = Math.hypot(b[0] - a[0], b[1] - a[1])
          [(b[0] - a[0]) / l, (b[1] - a[1]) / l, l]
        end
      end

      def segs; @dirs.size; end
      def dir(i); @dirs[i]; end

      # k 번째 점에서 중심선의 왼쪽으로 x 만큼 떨어진 자리 (꺾이는 곳은 양쪽 구간이 맞물리는 자리)
      def at(k, x)
        n = @pts.size
        k %= n if @closed
        d1 = @closed ? @dirs[(k - 1) % n] : (k.zero? ? nil : @dirs[k - 1])
        d2 = @closed ? @dirs[k % n] : (k == n - 1 ? nil : @dirs[k])
        n1 = d1 ? [-d1[1], d1[0]] : nil
        n2 = d2 ? [-d2[1], d2[0]] : nil
        m = if n1 && n2
              den = 1.0 + n1[0] * n2[0] + n1[1] * n2[1]
              den < 0.05 ? n2 : [(n1[0] + n2[0]) / den, (n1[1] + n2[1]) / den]
            else
              n1 || n2
            end
        [@pts[k][0] + m[0] * x, @pts[k][1] + m[1] * x]
      end

      # 양 끝을 e 만큼 줄인 길 (열린 길만)
      def trimmed(e)
        return self if @closed
        a = @pts.dup
        d0 = @dirs[0]; d1 = @dirs[-1]
        a[0] = [a[0][0] + d0[0] * e, a[0][1] + d0[1] * e]
        a[-1] = [a[-1][0] - d1[0] * e, a[-1][1] - d1[1] * e]
        Path.new(a, false)
      end

      def length; @dirs.inject(0.0) { |s, d| s + d[2] }; end
    end

    # 길을 따라가는 띠 하나 (가로 x0~x1, 높이 z0~z1; z 는 천장 면이 0, 아래가 -)
    def self.strip(ents, path, x0, x1, z0, z1, mat)
      path.segs.times do |i|
        j = i + 1
        a = path.at(i, x0); b = path.at(i, x1); c = path.at(j, x1); d = path.at(j, x0)
        q = lambda { |p2, z| Geom::Point3d.new(p2[0] * MM, p2[1] * MM, z * MM) }
        quads = [[q.call(a, z0), q.call(b, z0), q.call(c, z0), q.call(d, z0)], [q.call(a, z1), q.call(d, z1), q.call(c, z1), q.call(b, z1)],
                 [q.call(b, z0), q.call(b, z1), q.call(c, z1), q.call(c, z0)], [q.call(a, z0), q.call(d, z0), q.call(d, z1), q.call(a, z1)]]
        quads << [q.call(a, z0), q.call(a, z1), q.call(b, z1), q.call(b, z0)] if i.zero? && !path.closed
        quads << [q.call(d, z0), q.call(c, z0), q.call(c, z1), q.call(d, z1)] if i == path.segs - 1 && !path.closed
        quads.each do |pts|
          f = begin
            ents.add_face(pts)
          rescue StandardError
            nil
          end
          f.material = mat if f && mat
        end
      end
    end

    def self.colors(model, kind)
      white = kind == 'white'
      { body: Builder.mat(model, white ? '다빈_조명 프레임 화이트' : '다빈_조명 프레임 블랙', white ? [246, 246, 244] : [30, 30, 32]),
        glow: Builder.mat(model, '다빈_조명 확산판', [255, 250, 236]),
        slot: Builder.mat(model, '다빈_마그네틱 레일 속', [16, 16, 18]),
        lens: Builder.mat(model, '다빈_조명 렌즈', [255, 244, 214]) }
    end

    # 매입 라인조명 30: 날개 프레임(폭 40) + 가운데 확산판(폭 24). 양 끝은 프레임으로 막는다
    # ---- 평면 도형 도우미 (날개 모서리를 둥글게) ----
    def self.inset(poly, d)
      n = poly.size
      (0...n).map do |k|
        a = poly[(k - 1) % n]; b = poly[k]; c = poly[(k + 1) % n]
        l1 = Math.hypot(b[0] - a[0], b[1] - a[1]); l2 = Math.hypot(c[0] - b[0], c[1] - b[1])
        n1 = [-(b[1] - a[1]) / l1, (b[0] - a[0]) / l1]; n2 = [-(c[1] - b[1]) / l2, (c[0] - b[0]) / l2]
        den = 1.0 + n1[0] * n2[0] + n1[1] * n2[1]
        m = den < 0.05 ? n2 : [(n1[0] + n2[0]) / den, (n1[1] + n2[1]) / den]
        [b[0] + m[0] * d, b[1] + m[1] * d]
      end
    end

    def self.round_poly(poly, r, seg = 6)
      n = poly.size
      out = []
      n.times do |k|
        a = poly[(k - 1) % n]; b = poly[k]; c = poly[(k + 1) % n]
        u = [a[0] - b[0], a[1] - b[1]]; v = [c[0] - b[0], c[1] - b[1]]
        lu = Math.hypot(*u); lv = Math.hypot(*v)
        u = [u[0] / lu, u[1] / lu]; v = [v[0] / lv, v[1] / lv]
        cosv = u[0] * v[0] + u[1] * v[1]
        if cosv > 0.999 || cosv < -0.999
          out << b
          next
        end
        half = Math.acos(cosv) / 2.0
        t = [r / Math.tan(half), lu * 0.45, lv * 0.45].min
        rr = t * Math.tan(half)
        bis = [u[0] + v[0], u[1] + v[1]]; lb = Math.hypot(*bis)
        cen = [b[0] + bis[0] / lb * rr / Math.sin(half), b[1] + bis[1] / lb * rr / Math.sin(half)]
        p0 = [b[0] + u[0] * t, b[1] + u[1] * t]; p1 = [b[0] + v[0] * t, b[1] + v[1] * t]
        a0 = Math.atan2(p0[1] - cen[1], p0[0] - cen[0]); a1 = Math.atan2(p1[1] - cen[1], p1[0] - cen[0])
        da = a1 - a0
        da -= 2 * Math::PI while da > Math::PI
        da += 2 * Math::PI while da < -Math::PI
        (0..seg).each { |i| an = a0 + da * i / seg; out << [cen[0] + rr * Math.cos(an), cen[1] + rr * Math.sin(an)] }
      end
      out
    end

    def self.ccw(poly)
      ar = 0.0
      poly.each_with_index { |q, i| w = poly[(i + 1) % poly.size]; ar += q[0] * w[1] - w[0] * q[1] }
      ar >= 0 ? poly : poly.reverse
    end

    def self.band(pts, closed, hw, e0 = 0.0)
      n = pts.size
      if closed
        pp = ccw(pts)
        [inset(pp, -hw), inset(pp, hw)]
      else
        a = pts.map(&:dup)
        d0 = [a[1][0] - a[0][0], a[1][1] - a[0][1]]; l0 = Math.hypot(*d0)
        d1 = [a[-1][0] - a[-2][0], a[-1][1] - a[-2][1]]; l1 = Math.hypot(*d1)
        a[0] = [a[0][0] + d0[0] / l0 * e0, a[0][1] + d0[1] / l0 * e0]
        a[-1] = [a[-1][0] - d1[0] / l1 * e0, a[-1][1] - d1[1] / l1 * e0]
        side = lambda do |sg|
          (0...n).map do |k|
            n1 = k.zero? ? nil : begin; u = [a[k][0] - a[k - 1][0], a[k][1] - a[k - 1][1]]; l = Math.hypot(*u); [-u[1] / l, u[0] / l]; end
            n2 = k == n - 1 ? nil : begin; u = [a[k + 1][0] - a[k][0], a[k + 1][1] - a[k][1]]; l = Math.hypot(*u); [-u[1] / l, u[0] / l]; end
            m = if n1 && n2
                  den = 1.0 + n1[0] * n2[0] + n1[1] * n2[1]
                  den < 0.05 ? n2 : [(n1[0] + n2[0]) / den, (n1[1] + n2[1]) / den]
                else
                  n1 || n2
                end
            [a[k][0] + m[0] * hw * sg, a[k][1] + m[1] * hw * sg]
          end
        end
        [side.call(1) + side.call(-1).reverse]
      end
    end

    # 판 하나: 평면 도형(outer, 구멍 holes)을 z0 에서 아래로 t 만큼. 아래 가장자리는 반지름 rb 로 둥글린다.
    # 옆면·둥근 가장자리의 줄은 숨긴다 (각이 큰 모서리만 선으로 남는다)
    def self.plate(ents, outer, holes, z0, t, rb, mat)
      g = ents.add_group
      e = g.entities
      loops = [[ccw(outer), 1.0]] + holes.map { |hh| [ccw(hh).reverse, 1.0] }      # 구멍은 시계 방향 → 왼쪽이 판 쪽
      q = lambda { |p2, z| Geom::Point3d.new(p2[0] * MM, p2[1] * MM, z * MM) }
      paint = lambda { |f| f.material = mat; f.back_material = mat if f }
      steps = [[0.0, 0.0], [0.0, t - rb], [rb * 0.13, t - rb * 0.5], [rb * 0.5, t - rb * 0.13], [rb, t]]
      rings_all = loops.map do |lp, _|
        steps.map { |ins, dz| [ins.zero? ? lp : inset(lp, ins), z0 - dz] }
      end
      rings_all.each do |rings|
        rings.each_cons(2) do |(pa, za), (pb, zb)|
          n = pa.size
          n.times do |i|
            j = (i + 1) % n
            f = begin
              e.add_face([q.call(pa[i], za), q.call(pa[j], za), q.call(pb[j], zb), q.call(pb[i], zb)])
            rescue StandardError
              nil
            end
            paint.call(f) if f
          end
        end
      end
      [0, -1].each do |ix|                                  # 윗면(천장 쪽)과 아랫면
        f = e.add_face(rings_all[0][ix][0].map { |p2| q.call(p2, rings_all[0][ix][1]) })
        rings_all[1..-1].each do |rings|
          hf = e.add_face(rings[ix][0].map { |p2| q.call(p2, rings[ix][1]) })
          hf.erase! if hf && hf.valid?
        end
        f = e.grep(Sketchup::Face).select { |x| x.valid? && (x.normal.z.abs > 0.99) && (x.vertices[0].position.z - rings_all[0][ix][1] * MM).abs < 0.01 * MM }.max_by(&:area)
        paint.call(f) if f
      end
      e.grep(Sketchup::Edge).each do |ed|
        fs = ed.faces
        next unless fs.size == 2
        ed.soft = ed.smooth = true if fs[0].normal.angle_between(fs[1].normal) < 0.75 ||
                                      (fs[0].normal.z.abs < 0.99 && fs[1].normal.z.abs < 0.99)   # 꺾이는 곳 옆면·둥근 테두리의 맞물림 선도 숨긴다
      end
      g
    end

    # 납작한 판 (평면 도형 outer, 구멍 holes) 을 z0~z1 로 세운다. 둥근 모서리의 옆면 줄은 숨긴다
    def self.prism(ents, outer, holes, z0, z1, mat, soft_corners = false)
      q = lambda { |p2, z| Geom::Point3d.new(p2[0] * MM, p2[1] * MM, z * MM) }
      paint = lambda { |f| if f; f.material = mat; f.back_material = mat; end }
      loops = [ccw(outer)] + holes.map { |hh| ccw(hh) }
      [z0, z1].each do |z|
        f = ents.add_face(loops[0].map { |p2| q.call(p2, z) })
        holes.size.times do |k|
          hf = ents.add_face(loops[k + 1].map { |p2| q.call(p2, z) })
          hf.erase! if hf && hf.valid?
        end
        paint.call(f) if f && f.valid?
      end
      loops.each do |lp|
        n = lp.size
        n.times do |i|
          a = lp[i]; b = lp[(i + 1) % n]
          f = begin
            ents.add_face([q.call(a, z0), q.call(b, z0), q.call(b, z1), q.call(a, z1)])
          rescue StandardError
            nil
          end
          paint.call(f)
        end
      end
      ents.grep(Sketchup::Edge).each do |ed|
        fs = ed.faces
        next unless fs.size == 2 && (ed.start.position.z - ed.end.position.z).abs > 0.0001
        ed.soft = ed.smooth = true if fs[0].normal.angle_between(fs[1].normal) < 0.6 ||
                                      (soft_corners && fs[0].normal.z.abs < 0.01 && fs[1].normal.z.abs < 0.01)   # 꺾이는 곳 세로 맞물림 선
      end
    end

    def self.build_line(model, ents, path)
      c = colors(model, DabinLight.line_color)
      cap = 4.0
      # 날개 프레임: 모서리는 처음처럼 반듯하게 두고, 날개 테두리(아래 가장자리)를 R0.9 로 둥글게 굴린다. 한 장으로 이어진다
      hw = DabinLight.line_w / 2.0; dw = [hw - 8.0, 3.0].max       # 날개 8 씩, 나머지가 빛 나오는 폭
      fr = band(path.pts, path.closed, hw)
      op = band(path.pts, path.closed, dw, cap)
      if path.closed
        plate(ents, fr[0], [op[0]], 0.0, 1.2, 0.9, c[:body]).name = '날개 프레임'
        plate(ents, op[1], [fr[1]], 0.0, 1.2, 0.9, c[:body]).name = '날개 프레임 안쪽'
      else
        plate(ents, fr[0], [op[0]], 0.0, 1.2, 0.9, c[:body]).name = '날개 프레임'
      end
      strip(ents, path.trimmed(cap), -dw, dw, -0.5, 0.0, c[:glow])
      "매입 라인조명 #{DabinLight.line_w.round} #{DabinLight.line_color == 'black' ? '블랙' : '화이트'} L#{path.length.round}"
    end

    def self.box(ents, x0, x1, y0, y1, z0, z1, mat)
      strip(ents, Path.new([[x0, (y0 + y1) / 2.0], [x1, (y0 + y1) / 2.0]], false), -(y1 - y0) / 2.0, (y1 - y0) / 2.0, z0, z1, mat)
    end

    # 세로로 선 둥근 통 (지름 d, 높이 z0~z1). 옆면의 줄은 숨긴다
    def self.tube(ents, cx, cy, r, z0, z1, mat, bottom = nil)
      n = 24
      ring = (0...n).map { |i| an = 2 * Math::PI * i / n; [cx + r * Math.cos(an), cy + r * Math.sin(an)] }
      top = ents.add_face(ring.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, z1 * MM) })
      top.material = mat
      bot = ents.add_face(ring.reverse.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, z0 * MM) })
      bot.material = bottom || mat
      n.times do |i|
        a = ring[i]; b = ring[(i + 1) % n]
        f = ents.add_face([Geom::Point3d.new(a[0] * MM, a[1] * MM, z0 * MM), Geom::Point3d.new(b[0] * MM, b[1] * MM, z0 * MM),
                           Geom::Point3d.new(b[0] * MM, b[1] * MM, z1 * MM), Geom::Point3d.new(a[0] * MM, a[1] * MM, z1 * MM)])
        f.material = mat
        f.edges.each { |e| e.soft = e.smooth = true if (e.start.position.z - e.end.position.z).abs > 0.01 * MM }
      end
    end

    # 마그네틱 모듈 하나 (원점 = 레일 중심선 위의 모듈 한가운데, x = 레일 방향). 천장 면이 z 0, 아래가 -
    # ---- 마그네틱 레일 20 (매립형): 천장 속에 묻히는 몸통 폭 26 · 높이 32, 가운데 홈(폭 20)이 28 깊이로 푹 들어가 있다 ----
    #   천장은 몸통 폭 26 으로 구간마다 네모로 뚫고, 그 구멍은 다운라이트처럼 기록해 두어 옮기거나 지우면 따라간다
    #   홈 천장은 검정, 홈 안쪽 벽 위쪽에 구리 도체 두 줄. 몸통 아래 가장자리는 둥글게. 꺾이는 곳은 45도로 맞물린다
    RAIL_H = 32.0
    MOD_LEN = { 'spot' => 60.0, 'grill' => 226.0, 'bar' => 300.0 }.freeze

    def self.rrect(w, d, r)
      round_poly([[-w / 2.0, -d / 2.0], [w / 2.0, -d / 2.0], [w / 2.0, d / 2.0], [-w / 2.0, d / 2.0]], r)
    end

    # 둥근 회전체 (줄 없이 매끈하게). x = 레일 방향 자리
    def self.turn(ents, prof, mat, name, x = 0.0, smooth = nil)
      g = Builder.lathe(ents, prof, mat, smooth || (0...prof.size).to_a, name)
      g.transformation = Geom::Transformation.new(Geom::Point3d.new(x * MM, 0, 0)) if x != 0.0
      g.entities.grep(Sketchup::Face).each { |f| f.back_material = mat }
      g
    end

    # 위가 좁은 네모 깔때기 (아래 a0×b0 → 위 a1×b1, z0 → z1). 그릴 칸
    def self.cell(ents, cx, a0, b0, a1, b1, z0, z1, mat)
      q = lambda { |x, y, z| Geom::Point3d.new((cx + x) * MM, y * MM, z * MM) }
      lo = [[-a0, -b0], [a0, -b0], [a0, b0], [-a0, b0]]
      hi = [[-a1, -b1], [a1, -b1], [a1, b1], [-a1, b1]]
      4.times do |k|
        k2 = (k + 1) % 4
        f = ents.add_face(q.call(*lo[k], z0), q.call(*lo[k2], z0), q.call(*hi[k2], z1), q.call(*hi[k], z1))
        if f; f.material = mat; f.back_material = mat; end
      end
      f = ents.add_face(hi.map { |x, y| q.call(x, y, z1) })
      if f; f.material = mat; f.back_material = mat; end
    end

    # 모듈 하나. 원점 = 레일 중심선 · 레일 아래 면, x = 레일 방향, z 위쪽이 홈 속. 모서리는 모두 둥글다
    def self.rail_module(model, ents, kind, c, sw = 20.0)
      g = ents.add_group
      e = g.entities
      ring = Builder.mat(model, '다빈_조명 렌즈링', [150, 150, 152])
      case kind
      when 'spot'
        # 스팟 12W: 홈 속 어댑터(60×19, 끝이 둥근 막대) + 가는 목 + 아래를 보는 원통 헤드(지름 50 · 길이 72, 위아래 모서리 둥글게)
        #          헤드 아래 속은 검은 깔때기(눈부심 방지), 그 안에 렌즈
        aw = sw - 1.0
        plate(e, rrect(60.0, aw, [6.0, aw / 2.0 - 0.5].min), [], 27.0, 27.0, 1.0, c[:body])
        turn(e, [[0.0, 0.0], [6.5, 0.0], [6.5, -12.0], [8.0, -13.5], [0.0, -13.5]], c[:body], '목', 0.0, [])
        turn(e, [[0.0, -13.5], [22.0, -13.5], [24.0, -14.0], [24.8, -15.2], [25.0, -17.0], [25.0, -84.0], [24.8, -85.6], [24.0, -86.6], [22.6, -87.2], [21.0, -87.2],
                 [21.0, -74.0], [0.0, -74.0]], c[:body], '헤드', 0.0, [2, 3, 7, 8])
        turn(e, [[21.0, -87.1], [15.0, -76.0], [0.0, -76.0], [0.0, -75.5], [15.5, -75.5], [21.0, -84.5]], c[:slot], '눈부심 방지 깔때기', 0.0, [])
        turn(e, [[0.0, -76.05], [14.8, -76.05], [14.8, -76.7], [11.0, -77.8], [6.0, -78.3], [0.0, -78.5]], c[:lens], '렌즈', 0.0, [3, 4])
        g.name = '마그네틱 스팟 12W'
      when 'grill'
        # 그릴 12W 8구 (226×19.4): 멀티 매입등과 같은 모양 — 둥근 틀 아래 면에 네모 칸 8개, 칸마다 검은 깔때기 위 끝에 렌즈
        n = 8; lw = 226.0; fw = sw - 0.6; side = 2.0; endw = 4.0; web = 1.6
        ca = (lw - 2 * endw - (n - 1) * web) / n
        cb = fw - 2 * side
        xs = (0...n).map { |k| -lw / 2.0 + endw + ca / 2.0 + k * (ca + web) }
        holes = xs.map { |x| [[x - ca / 2, -cb / 2], [x + ca / 2, -cb / 2], [x + ca / 2, cb / 2], [x - ca / 2, cb / 2]] }
        plate(e, rrect(lw, fw, [3.0, fw / 2.0 - 0.5].min), holes, 27.0, 27.0, 0.6, c[:body])
        blk = c[:slot]
        tw = [3.6, cb / 2.0 * 0.5].min; rr = tw * 0.94; lr = tw * 0.78    # 칸 위 끝 · 렌즈링 · 렌즈 (폭에 맞춰)
        xs.each do |x|
          cell(e, x, ca / 2 + 0.6, cb / 2 + 0.6, tw, tw, 0.0, 13.0, blk)
          turn(e, [[0.0, 12.95], [rr, 12.95], [rr, 12.2], [0.0, 12.2]], ring, '렌즈링', x, [])
          turn(e, [[0.0, 12.15], [lr, 12.15], [lr * 0.86, 11.7], [0.0, 11.5]], c[:lens], '렌즈', x, [2])
        end
        g.name = '마그네틱 그릴 12W 8구'
      else
        # 라인 바 12W (300×19.4): 둥근 몸통 아래에 1.5 들어간 유백 확산판
        bw = sw - 0.6; dfw = [bw - 6.4, 3.0].max
        plate(e, rrect(300.0, bw, [3.0, bw / 2.0 - 0.5].min), [rrect(292.0, dfw, [2.0, dfw / 2.0 - 0.3].min)], 27.0, 27.0, 0.6, c[:body])
        prism(e, rrect(292.0, dfw, [2.0, dfw / 2.0 - 0.3].min), [], 1.5, 3.0, c[:glow])
        g.name = '마그네틱 라인 바 300 12W'
      end
      g
    end

    def self.build_rail(model, ents, path)
      c = colors(model, DabinLight.rail_color)
      cu = Builder.mat(model, '다빈_마그네틱 도체', [186, 118, 56])
      cap = 3.0; h = RAIL_H; rh = rail_half; sh2 = rh - 3.0
      # 매립형: 몸통은 천장 속(z 0 ~ 32)에 들어가고, 아래 면이 천장 면과 같은 높이. 보이는 것은 테두리 3 과 홈 20
      sh = band(path.pts, path.closed, rh)
      sl = band(path.pts, path.closed, sh2, cap)
      tp = band(path.pts, path.closed, sh2 - 0.05, cap + 0.05)          # 홈 천장 (옆벽과 겹치지 않게 0.05 띄움)
      cu0 = band(path.pts, path.closed, sh2 - 0.05, cap + 0.05)
      cu1 = band(path.pts, path.closed, sh2 - 0.4, cap + 0.4)
      g = ents.add_group; g.name = '레일 몸통'
      if path.closed
        prism(g.entities, sh[0], [sl[0]], 0.0, h, c[:body], true)
        g2 = ents.add_group; g2.name = '레일 몸통 안쪽'; prism(g2.entities, sl[1], [sh[1]], 0.0, h, c[:body], true)
        g = ents.add_group; g.name = '홈 천장'; prism(g.entities, tp[0], [tp[1]], h - 4.0, h - 2.0, c[:slot], true)
        g = ents.add_group; g.name = '도체'; prism(g.entities, cu0[0], [cu1[0]], h - 10.0, h - 7.0, cu, true); prism(g.entities, cu1[1], [cu0[1]], h - 10.0, h - 7.0, cu, true)
      else
        prism(g.entities, sh[0], [sl[0]], 0.0, h, c[:body], true)
        g = ents.add_group; g.name = '홈 천장'; prism(g.entities, tp[0], [], h - 4.0, h - 2.0, c[:slot], true)
        g = ents.add_group; g.name = '도체'; prism(g.entities, cu0[0], [cu1[0]], h - 10.0, h - 7.0, cu, true)
      end
      kinds = DabinLight.rail_mods
      count = Hash.new(0)
      unless kinds.empty?
        maxl = kinds.map { |k| MOD_LEN[k] }.max
        gap = [DabinLight.rail_gap, maxl + 20.0].max
        idx = 0
        path.segs.times do |i|
          d = path.dir(i)
          room = d[2] - 2 * 40.0 - maxl            # 꺾이는 곳·끝에서 40 은 비운다
          next if room < 0
          k = (room / gap).floor + 1
          first = (d[2] - (k - 1) * gap) / 2.0
          a = path.pts[i]
          k.times do |j|
            kind = kinds[idx % kinds.size]; idx += 1
            t = first + j * gap
            m = rail_module(model, ents, kind, c, 2 * (rail_half - 3.0))
            o = Geom::Point3d.new((a[0] + d[0] * t) * MM, (a[1] + d[1] * t) * MM, 0)
            m.transformation = Geom::Transformation.axes(o, Geom::Vector3d.new(d[0], d[1], 0), Geom::Vector3d.new(-d[1], d[0], 0), Geom::Vector3d.new(0, 0, 1))
            count[kind] += 1
          end
        end
      end
      names = { 'spot' => '스팟', 'grill' => '그릴', 'bar' => '라인 바' }
      tail = kinds.map { |k| "#{names[k]} #{count[k]}" }.join(' · ')
      "마그네틱 레일 #{(2 * (rail_half - 3.0)).round} #{DabinLight.rail_color == 'white' ? '화이트' : '블랙'} L#{path.length.round}#{tail.empty? ? '' : " · #{tail}"}"
    end

    # 천장 면 찾기 (아래에서 올려다봄). 선 바로 위는 선에 걸릴 수 있어 옆으로 조금 비킨 자리도 본다
    def self.ceiling_hit(model, pt, side)
      tool = LightTool.allocate
      [0.0, 3.0, -3.0].each do |off|
        hh = begin
          tool.hit_at(model, pt.x.to_f + side.x * off * MM, pt.y.to_f + side.y * off * MM, pt.z.to_f)
        rescue StandardError
          nil
        end
        return { pt: pt, face: hh[:face], tr: hh[:tr], path: hh[:path] } if hh
      end
      nil
    end

    # 마그네틱 레일 타공 계획: 꺾이는 곳은 직각만. 구간마다 네모 구멍 [시작, 끝] (꺾이는 칸은 앞 구간이 갖는다)
    def self.rail_plan(path)
      half = rail_half
      segn = path.segs
      (0...segn).map do |i|
        d = path.dir(i)
        nxt = path.closed ? path.dir((i + 1) % segn) : (i < segn - 1 ? path.dir(i + 1) : nil)
        prv = path.closed ? path.dir((i - 1) % segn) : (i > 0 ? path.dir(i - 1) : nil)
        [prv, nxt].compact.each do |oo|
          fail('매립 마그네틱 레일은 꺾이는 곳이 직각(90도)이어야 합니다. 직각으로 꺾인 선만 골라 주세요.') if (d[0] * oo[0] + d[1] * oo[1]).abs > 0.03
        end
        s0 = prv ? half : 0.0
        s1 = nxt ? d[2] + half : d[2]
        fail("선이 너무 짧습니다 (한 구간이 #{(2 * half + 30).round} 보다 길어야 합니다).") if s1 - s0 < 2 * half + 30.0
        { i: i, d: d, s0: s0, s1: s1 }
      end
    end

    # 클릭해서 찍은 점들 → [점 목록, 닫혔는지, 지울 선(없음)]. 겹친 점과 일직선 위의 중간 점은 뺀다
    def self.tidy(given)
      pts = []
      given.each { |q| pts << q if pts.empty? || pts.last.distance(q).to_f > 0.5 * MM }
      closed = pts.size >= 4 && pts.first.distance(pts.last).to_f < 1.0 * MM
      pts.pop if pts.size >= 2 && pts.first.distance(pts.last).to_f < 1.0 * MM
      fail('선이 너무 짧습니다. 두 곳 이상을 클릭해 주세요.') if pts.size < 2
      out = []
      n = pts.size
      n.times do |i|
        a = pts[(i - 1) % n]; b = pts[i]; c = pts[(i + 1) % n]
        if !closed && (i.zero? || i == n - 1)
          out << b
          next
        end
        u = b - a; v = c - b
        next if u.length.to_f < 0.1 * MM
        cr = (u.x * v.y - u.y * v.x) / (u.length.to_f * [v.length.to_f, 1.0e-9].max)
        out << b if cr.abs > 0.002 || (u % v) < 0
      end
      fail('선이 너무 짧습니다.') if out.size < 2
      closed = false if closed && out.size < 3
      [out, closed, []]
    end

    # given = 클릭해서 찍은 점들(PathTool). 없으면 예전처럼 고른 선을 따라 만든다
    def self.run(model, given = nil)
      kind = DabinLight.kind
      pts3, closed, edges = given ? tidy(given) : chain(model)
      o = pts3[0]
      zc = o.z.to_f
      path = Path.new(pts3.map { |q| [(q.x.to_f - o.x.to_f) / MM, (q.y.to_f - o.y.to_f) / MM] }, closed)
      plan = kind == 'rail' ? rail_plan(path) : []
      model.start_operation(kind == 'rail' ? '마그네틱 조명 넣기' : '라인조명 넣기', true)
      begin
        # 그은 선은 먼저 지운다 — 면을 가르기만 하는 선이나 혼자 있는 선만 (다른 면의 테두리는 건드리지 않는다)
        edges.each do |e|
          next unless e.valid?
          fs = e.faces
          ok = fs.empty? || (fs.size == 2 && fs[0].normal.parallel?(fs[1].normal) && (fs[0].material == fs[1].material))
          e.erase! if ok
        end
        g = model.active_entities.add_group
        g.transformation = model.edit_transform.inverse * Geom::Transformation.new(o)
        g.set_attribute(DICT, 'light', kind)            # 천장을 찾을 때 이 조명은 건너뛰게
        g.set_attribute(DICT, 'temp', DabinLight.temp) if TEMP_KINDS.include?(kind.to_s)
        # 천장 타공을 먼저 낸다 — 레일·모듈을 먼저 넣으면 천장을 찾는 선이 모듈(그릴 아래 면 등)에 걸려 엉뚱한 면을 뚫는다
        cut = 0
        cuts = []
        plan.each do |pc|
          d = pc[:d]
          len = pc[:s1] - pc[:s0]
          mid = (pc[:s0] + pc[:s1]) / 2.0
          a = path.pts[pc[:i]]
          lx = a[0] + d[0] * mid; ly = a[1] + d[1] * mid
          wc = Geom::Point3d.new(o.x.to_f + lx * MM, o.y.to_f + ly * MM, zc)
          # 구간마다 타공 자리를 기록하는 조각 (천장 속 윗면에 중심 십자선)
          sg = g.entities.add_group
          zt = (RAIL_H + 1.0) * MM
          sg.entities.add_line([-len / 2.0 * MM, 0, zt], [len / 2.0 * MM, 0, zt])
          sg.entities.add_line([0, -rail_half * MM, zt], [0, rail_half * MM, zt])
          sg.transformation = Geom::Transformation.axes(Geom::Point3d.new(lx * MM, ly * MM, 0), Geom::Vector3d.new(d[0], d[1], 0),
                                                        Geom::Vector3d.new(-d[1], d[0], 0), Geom::Vector3d.new(0, 0, 1))
          sg.name = "마그네틱 레일 타공 L#{len.round}"
          dfn = sg.definition
          dfn.set_attribute(DICT, 'light', 'rail')
          dfn.set_attribute(DICT, 'hole_w', len)
          dfn.set_attribute(DICT, 'hole_d', 2 * rail_half)
          shape = [0.0, len, 2 * rail_half, Math.atan2(d[1], d[0])]
          hit = ceiling_hit(model, wc, Geom::Vector3d.new(-d[1], d[0], 0))
          next unless hit
          cuts << [hit[:face].parent.entities, hit[:tr], wc, len, Math.atan2(d[1], d[0])]
          Holes.clear_patches(hit[:face].parent.entities, hit[:tr], wc, shape)
          Builder.cut_outline(hit, Holes.outline(wc.x.to_f, wc.y.to_f, zc, shape))
          Holes.register(model, sg, wc, shape)
          cut += 1
        end
        # 옆 구간 구멍을 낼 때 맞닿은 선 때문에 먼저 낸 구멍에 천장 면이 다시 생길 수 있다 → 구멍 속에 생긴 면은 지운다
        cuts.each do |ents, tr, wc, len, ang|
          ca = Math.cos(ang); sa = Math.sin(ang)
          inside = lambda do |q|
            dx = (q.x.to_f - wc.x.to_f) / MM; dy = (q.y.to_f - wc.y.to_f) / MM
            u = dx * ca + dy * sa; v = -dx * sa + dy * ca
            u.abs <= len / 2.0 + 0.05 && v.abs <= rail_half + 0.05 && (q.z.to_f - zc).abs < 0.5 * MM
          end
          ents.grep(Sketchup::Face).each do |f|
            next unless f.valid? && f.normal.parallel?(Z_AXIS)
            f.erase! if f.vertices.all? { |vx| inside.call(vx.position.transform(tr)) }
          end
          # 구간과 구간이 만나는 자리(꺾이는 곳)에 구멍을 가로지르는 선이 남는다 → 면이 하나도 안 붙은 그 선은 지운다 (밑에서 보면 레일을 가로지르는 선으로 보였다)
          ents.grep(Sketchup::Edge).each do |ed|
            next unless ed.valid? && ed.faces.empty?
            ed.erase! if inside.call(ed.start.position.transform(tr)) && inside.call(ed.end.position.transform(tr))
          end
        end
        name = kind == 'rail' ? build_rail(model, g.entities, path) : build_line(model, g.entities, path)
        g.name = name
        g.set_attribute(DICT, 'light', kind)
        g.set_attribute(DICT, 'temp', DabinLight.temp) if TEMP_KINDS.include?(kind.to_s)
        g.set_attribute(DICT, 'len', path.length.round)
        g.layer = model.layers['조명'] || model.layers.add('조명')
        model.commit_operation
        model.selection.clear
        model.selection.add(g) if g.valid?
        DabinLight.log("선 조명: #{name} | 구간 #{path.segs} #{closed ? '닫힘' : '열림'} | 타공 #{cut}/#{plan.size}")
        Sketchup.status_text = "#{name} 을(를) 넣었습니다.#{cut < plan.size ? ' (천장 면을 못 찾은 곳은 타공 없이 넣었습니다)' : ''}"
      rescue StandardError => e
        model.abort_operation
        raise e
      end
    rescue ArgumentError => e
      UI.messagebox(e.message)
    rescue StandardError => e
      DabinLight.log("선 조명 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      UI.messagebox("조명을 넣지 못했습니다.\n#{e.class}: #{e.message}")
    end
  end

  # ---------------------------------------------------------------
  module Builder
    # 빛 나오는 판(확산판 · 렌즈 · COB · 전구)의 재질은 이름 끝에 Emissive 를 붙인다 → 엔스케이프가 스스로 빛나는 재질로 읽는다.
    #   예전 이름으로 이미 들어 있는 재질은 이름만 바꿔 그대로 쓴다 (넣어 둔 조명도 같이 바뀐다)
    EMISSIVE = /확산|렌즈(?!링)|조명빛|COB|LED 발광|전구/ unless defined?(EMISSIVE)

    def self.mat(model, name, rgb)
      if name =~ EMISSIVE && name !~ /emissive/i
        lit = "#{name} Emissive"
        old = model.materials[name]
        begin
          old.name = lit if old && model.materials[lit].nil?
        rescue StandardError
          nil
        end
        name = lit
      end
      m = model.materials[name]
      unless m
        m = model.materials.add(name)
        m.color = Sketchup::Color.new(*rgb)
      end
      m
    end

    LATHE_SEGS = 48 unless defined?(LATHE_SEGS)

    # 회전체. profile = [[반지름, 높이], ...] 닫힌 단면. smooth = 선을 숨길(둥글게 이어질) 단면 꼭짓점 번호
    def self.lathe(parent, profile, mat, smooth, name)
      g = parent.add_group
      g.name = name
      rings = profile.map do |r, z|
        if r < 0.001
          [Geom::Point3d.new(0, 0, z * MM)]
        else
          (0...LATHE_SEGS).map do |k|
            a = 2.0 * Math::PI * k / LATHE_SEGS
            Geom::Point3d.new(r * Math.cos(a) * MM, r * Math.sin(a) * MM, z * MM)
          end
        end
      end
      mesh = Geom::PolygonMesh.new
      n = profile.size
      n.times do |i|
        ri = rings[i]
        rj = rings[(i + 1) % n]
        LATHE_SEGS.times do |k|
          k2 = (k + 1) % LATHE_SEGS
          poly = [ri[k % ri.size], ri[k2 % ri.size], rj[k2 % rj.size], rj[k % rj.size]].uniq
          mesh.add_polygon(poly) if poly.size >= 3
        end
      end
      g.entities.add_faces_from_mesh(mesh, 0, mat, mat)
      keys = smooth.map { |i| profile[i] }
      g.entities.grep(Sketchup::Edge).each do |e|
        p1 = e.start.position
        p2 = e.end.position
        r1 = Math.hypot(p1.x.to_f, p1.y.to_f) / MM
        r2 = Math.hypot(p2.x.to_f, p2.y.to_f) / MM
        z1 = p1.z.to_f / MM
        z2 = p2.z.to_f / MM
        ring = (r1 - r2).abs < 0.01 && (z1 - z2).abs < 0.01
        # 둘레를 도는 선만 남기고(그중 둥글게 이어지는 곳은 숨김), 나머지 세로·대각 선은 모두 숨긴다
        if !ring || keys.any? { |kr, kz| (kr - r1).abs < 0.03 && (kz - z1).abs < 0.03 }
          e.soft = true
          e.smooth = true
        end
      end
      g
    end

    # 호른(나팔) 곡면: 목에서는 수직, 입구에서는 수평으로 퍼져 테와 이어진다
    def self.horn_points(s, n = 16)
      (0..n).map do |i|
        t = i.to_f / n * Math::PI / 2
        [s[:throat_r] + (s[:mouth_r] - s[:throat_r]) * (1 - Math.cos(t)),
         s[:throat_z] - (s[:throat_z] + s[:flange_t]) * Math.sin(t)]
      end
    end

    def self.body_profile(s)
      fr = s[:flange_r]; ft = s[:flange_t]
      horn_points(s) + [[fr - 0.6, -ft], [fr - 0.17, -ft + 0.25], [fr, -ft + 0.7], [fr, -0.3],
                        [s[:can_r], 0.0], [s[:can_r], s[:can_h]], [s[:top_r], s[:top_z]], [s[:throat_r], s[:top_z]]]
    end

    # 실링팬 컴포넌트 (원점 = 천장면의 중심. 아래로 170 내려온다)
    def self.fan_definition(model)
      fs = DabinLight.fan_size; sp = DabinLight.fan_specs[fs]
      cname, body_rgb, blade_rgb = DabinLight.fan_colors[DabinLight.fan_color]
      name = "실링팬 #{sp[:name]} #{cname}"
      d, fresh = take(model, name, 2)
      return d unless fresh
      e = d.entities
      body = mat(model, "다빈_실링팬몸통_#{cname.split('-').first}", body_rgb)
      blade = mat(model, "다빈_실링팬날개_#{cname.split('-').last}", blade_rgb)
      ringm = mat(model, '다빈_실링팬띠', [58, 58, 60])
      lathe(e, DabinLight.fan_body_profile, body, [3], '몸통(원통)')
      lathe(e, DabinLight.fan_ring_profile, ringm, [], '띠')
      lathe(e, DabinLight.fan_hub_profile, body, [2, 5, 6, 7], '허브')
      # 날개 한 장을 만들어 120도씩 돌려 세 장
      bname = "실링팬 날개 #{fs}인치 #{cname.split('-').last}"
      bd, bfresh = take(model, bname, 2)
      if bfresh
        be = bd.entities
        sec = DabinLight.fan_blade_sections(sp).map { |ring| ring.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM) } }
        mesh = Geom::PolygonMesh.new
        (0...sec.size - 1).each do |i|
          a = sec[i]; b = sec[i + 1]
          6.times do |k|
            k2 = (k + 1) % 6
            [[a[k], a[k2], b[k2]], [a[k], b[k2], b[k]]].each do |tri|
              pts = tri.uniq { |q| [q.x.round(6), q.y.round(6), q.z.round(6)] }
              mesh.add_polygon(pts) if pts.size == 3
            end
          end
        end
        be.add_faces_from_mesh(mesh, 0, blade, blade)
        # 날개 면 안의 선은 모두 숨기고(둥글게 이어짐), 날카로운 앞전·뒷전만 남긴다
        be.grep(Sketchup::Edge).each do |ed|
          fs2 = ed.faces
          next unless fs2.size == 2 && (fs2[0].normal % fs2[1].normal) > 0.55
          ed.soft = true
          ed.smooth = true
        end
      end
      3.times do |k|
        e.add_instance(bd, Geom::Transformation.rotation(ORIGIN, Z_AXIS, (90.0 + 120.0 * k) * Math::PI / 180.0))
      end
      d.description = "실링팬 #{sp[:name]} / 날개 지름 Φ#{(sp[:tip] * 2).round} · 높이 #{sp[:height].round} / 원점 = 천장면 중심"
      d.set_attribute(DICT, 'light', 'fan')
      d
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

    # 천장 속 본체 윗면에 어느 회사 것인지 글자로 적는다 (위에서 내려다본 천장도에서 알아보게)
    #   첫 줄: LG SYSTEM A/C / SAMSUNG SYSTEM A/C   둘째 줄: 거실용·방용과 판넬 크기
    def self.ac_label(model, body_group, sp)
      ink = mat(model, '다빈_에어컨_글자', [40, 44, 52])
      brand = sp[:brand] == 'lg' ? 'LG' : 'SAMSUNG'
      use = sp[:name].include?('거실') ? '거실용' : '방용'
      z = sp[:bh] * MM + 0.6 * MM
      [["#{brand} SYSTEM A/C", 'Arial', 95.0, 62.0], ["#{use} #{sp[:w].round}×#{sp[:d].round}", 'Malgun Gothic', 60.0, -78.0]].each do |txt, font, h, yc|
        tg = body_group.entities.add_group
        ok = tg.entities.add_3d_text(txt, TextAlignCenter, font, true, false, h * MM, 0.0, 0.0, true, 0.0)
        unless ok && tg.valid? && tg.entities.size > 0
          tg.erase! if tg.valid?
          next
        end
        tg.entities.grep(Sketchup::Face).each { |f| f.material = ink; f.back_material = ink }
        bb = tg.bounds
        k = [1.0, sp[:bw] * 0.84 * MM / [bb.width.to_f, 1.0e-6].max].min      # 본체 폭을 넘지 않게
        c = bb.center
        tg.transformation = Geom::Transformation.new(Geom::Point3d.new(0, yc * MM, z)) *
                            Geom::Transformation.scaling(k) *
                            Geom::Transformation.new(Geom::Vector3d.new(-c.x, -c.y, -bb.min.z))
        tg.name = '이름표'
      end
    rescue StandardError => e
      DabinLight.log("에어컨 이름표 오류: #{e.class}: #{e.message}")
    end

    # 시스템에어컨 컴포넌트 (원점 = 천장면의 판넬 중심. 판넬은 아래로, 본체는 천장 속으로)
    # 모양은 ac_*.json 의 면 자료를 그대로 읽어 만든다. 판넬과 본체는 따로 묶는다
    def self.ac_definition(model)
      key = DabinLight.ac_model; sp = DabinLight.ac_specs[key]
      name = sp[:name]
      d, fresh = take(model, name, 5)
      return d unless fresh
      require 'json'
      dir = File.dirname(__FILE__)
      path = File.join(dir, "ac_#{key}.json")
      raise '시스템에어컨 모양 파일이 없습니다.' unless File.exist?(path)
      data = JSON.parse(File.read(path, encoding: 'UTF-8'))
      names = { 'white' => '화이트', 'dotted' => '무풍 마이크로홀', 'dark' => '풍도 내부', 'grille' => '루버', 'disp' => '수신부', 'led' => '표시등',
                'filter' => '프리필터', 'back' => '판넬 뒷면', 'body' => '본체 함석', 'copper' => '동관', 'pvc' => '드레인' }
      tex = { 'filter' => 'ac_filter.jpg', 'dotted' => 'ac_mupung.jpg' }
      [['panel', '판넬'], ['body', '본체(천장 속)']].each do |gk, gname|
        part = data['parts'][gk]
        next unless part
        g = d.entities.add_group
        part.each do |mk, polys|
          m = mat(model, "다빈_에어컨_#{names[mk] || mk}", data['colors'][mk] || [240, 240, 240])
          tf = tex[mk] && File.join(dir, tex[mk])
          if tf && File.exist?(tf) && m.texture.nil?
            m.texture = tf
            m.texture.size = 40.0 * MM
          end
          mesh = Geom::PolygonMesh.new
          polys.each do |poly|
            pts = poly.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM) }
            mesh.add_polygon(pts)
          end
          g.entities.add_faces_from_mesh(mesh, 0, m, m)
        end
        # 한 면으로 이어지거나 둥글게 이어지는 곳의 선은 숨긴다 (각진 모서리 선만 남긴다)
        # 직각으로 꺾이는 모서리 선만 남기고, 둥글게 말리는 곳의 가는 선은 모두 숨긴다 (60도 안쪽으로 이어지면 숨김)
        cnt = [0, 0, 0]
        g.entities.grep(Sketchup::Edge).each do |ed|
          fs = ed.faces
          if fs.size != 2
            cnt[2] += 1
            # 면이 하나만 붙은 아주 가는 틈의 선(둥근 테두리 속)은 숨긴다
            if fs.size == 1 && ed.length.to_f > 0 && fs[0].area.to_f / ed.length.to_f < 1.2 * MM
              ed.soft = true
              ed.smooth = true
            end
            next
          end
          if (fs[0].normal % fs[1].normal).abs > 0.5
            ed.soft = true
            ed.smooth = true
            cnt[0] += 1
          else
            cnt[1] += 1
          end
        end
        ac_label(model, g, sp) if gk == 'body'
        DabinLight.log("에어컨 #{key} #{gname}: 면 #{g.entities.grep(Sketchup::Face).size} | 숨긴 선 #{cnt[0]} 남긴 선 #{cnt[1]} 면이 둘이 아닌 선 #{cnt[2]}")
        g.name = gname
      end
      d.description = "#{sp[:name]} / 판넬 #{sp[:w].round}×#{sp[:d].round} · 천장 아래로 #{sp[:t].round} / 원점 = 천장면의 판넬 중심"
      d.set_attribute(DICT, 'light', 'ac')
      d.set_attribute(DICT, 'ac_bw', sp[:bw])
      d.set_attribute(DICT, 'ac_bd', sp[:bd])
      d
    end

    # 식탁등 컴포넌트 (원점 = 천장면의 등 중심, 등은 아래로 매달린다). pend_*.json 의 면 자료를 그대로 읽는다
    #   parts = 색만 있는 면 / mapped = 나뭇결 그림을 자리 맞춰 입히는 면 [점들, 그림 좌표]
    def self.pend_definition(model)
      key = DabinLight.pend_model; sp = DabinLight.pend_specs[key]
      d, fresh = take(model, sp[:name], 1)
      return d unless fresh
      require 'json'
      dir = File.dirname(__FILE__)
      path = File.join(dir, sp[:file])
      raise '식탁등 모양 파일이 없습니다.' unless File.exist?(path)
      data = JSON.parse(File.read(path, encoding: 'UTF-8'))
      g = d.entities.add_group
      (data['parts'] || {}).each do |mk, polys|
        m = mat(model, "다빈_#{data['names'][mk] || mk}", data['colors'][mk] || [245, 245, 243])
        mesh = Geom::PolygonMesh.new
        polys.each { |poly| mesh.add_polygon(poly.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM) }) }
        g.entities.add_faces_from_mesh(mesh, 0, m, m)
      end
      (data['mapped'] || {}).each do |mk, list|
        m = mat(model, "다빈_#{data['names'][mk] || mk}", data['colors'][mk] || [200, 170, 130])
        tf = File.join(dir, data['tex'][mk].to_s)
        m.texture = tf if data['tex'][mk] && File.exist?(tf) && m.texture.nil?
        list.each do |pts, uvs|
          p3 = pts.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM) }
          f = begin
            g.entities.add_face(p3)
          rescue StandardError
            nil
          end
          next unless f
          map = []
          p3.each_with_index { |q, i| map << q << Geom::Point3d.new(uvs[i][0], uvs[i][1], 0) }
          [true, false].each do |front|
            begin
              f.position_material(m, map.first(8), front)
            rescue StandardError
              begin
                f.position_material(m, map.first(6), front)
              rescue StandardError
                front ? f.material = m : f.back_material = m
              end
            end
          end
        end
      end
      # 각진 모서리 선만 남기고, 둥글게 이어지는 곳의 선은 숨긴다 (가장자리 부드럽게와 같은 효과)
      g.entities.grep(Sketchup::Edge).each do |ed|
        fs = ed.faces
        next unless fs.size == 2 && (fs[0].normal % fs[1].normal).abs > 0.5
        ed.soft = true
        ed.smooth = true
      end
      g.name = sp[:name]
      d.description = "#{sp[:name]} / 천장에서 맨 아래까지 #{sp[:h].round} / 원점 = 천장면의 등 중심"
      d.set_attribute(DICT, 'light', 'pend')
      d
    end

    # 엣지등 컴포넌트 (원점 = 천장면의 등 중심. 등은 천장 아래로 붙는다). 모양은 edge_*.json 의 면 자료를 그대로 읽어 만든다
    def self.edge_definition(model)
      key = DabinLight.edge_model; sp = DabinLight.edge_specs[key]
      name = sp[:name]
      if sp[:skp]          # 소스 파일로 들어 있는 것(환풍기): 그 파일을 그대로 불러 쓴다
        file = File.join(File.dirname(__FILE__), sp[:skp])
        raise "#{name} 모양 파일이 없습니다." unless File.exist?(file)
        d = begin
          model.definitions.load(file, allow_newer: true)
        rescue ArgumentError
          model.definitions.load(file)
        end
        d.set_attribute(DICT, 'light', 'equip')
        return d
      end
      d, fresh = take(model, name, 1)
      return d unless fresh
      require 'json'
      path = File.join(File.dirname(__FILE__), "#{DabinLight.equip? ? 'equip' : 'edge'}_#{key}.json")
      raise '엣지등 모양 파일이 없습니다.' unless File.exist?(path)
      data = JSON.parse(File.read(path, encoding: 'UTF-8'))
      names = { 'frame' => '프레임 화이트', 'diff' => '확산커버', 'base' => '베이스 철판', 'gap' => '틈', 'accent' => '포인트 라인 실버', 'screw' => '나사', 'slot' => '나사홈' }
      g = d.entities.add_group
      data['parts']['light'].each do |mk, polys|
        m = mat(model, "다빈_#{DabinLight.equip? ? '천장설비' : '엣지등'}_#{names[mk] || mk}", data['colors'][mk] || [245, 245, 243])
        mesh = Geom::PolygonMesh.new
        polys.each { |poly| mesh.add_polygon(poly.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM) }) }
        g.entities.add_faces_from_mesh(mesh, 0, m, m)
      end
      # 직각으로 꺾이는 모서리 선만 남기고, 둥글게 이어지는 곳의 선은 숨긴다
      g.entities.grep(Sketchup::Edge).each do |ed|
        fs = ed.faces
        if fs.size == 2
          next unless (fs[0].normal % fs[1].normal).abs > 0.5
        elsif !(fs.size == 1 && ed.length.to_f > 0 && fs[0].area.to_f / ed.length.to_f < 1.2 * MM)
          next
        end
        ed.soft = true
        ed.smooth = true
      end
      g.name = sp[:name]
      d.description = "#{sp[:name]} / 원점 = 천장면의 등 중심"
      d.set_attribute(DICT, 'light', DabinLight.equip? ? 'equip' : 'edge')
      d
    end

    # 주방수전 컴포넌트 (원점 = 베이스 바닥 중심, 싱크 쪽 = -y). 모양은 faucet_*.json 의 면 자료를 그대로 읽어 만든다
    def self.faucet_definition(model)
      key = DabinLight.faucet_model; sp = DabinLight.faucet_specs[key]
      name = sp[:name]
      d = model.definitions[name]
      # fver = 모양 판. 2 = 핸들·헤드 이음을 몸체 속까지 넣어 틈을 없앤 판. 4 = 원뿔 목은 취소하고 2 의 모양으로 되돌림. 예전 판이 모델에 있으면 그 자리에서 새 모양으로 바꾼다
      return d if d && d.valid? && d.entities.size > 0 && d.get_attribute(DICT, 'item') == 'faucet' && d.get_attribute(DICT, 'fver').to_i == 4
      require 'json'
      path = File.join(File.dirname(__FILE__), "faucet_#{key}.json")
      raise '수전 모양 파일이 없습니다.' unless File.exist?(path)
      data = JSON.parse(File.read(path, encoding: 'UTF-8'))
      if d && d.valid?
        d.entities.clear!
      else
        d = model.definitions.add(name)
      end
      names = { 'nickel' => '무광 니켈', 'panel' => '폭포수 패널', 'black' => '블랙', 'dot' => '노즐 점', 'sdot' => '실리콘 노즐', 'sil' => '실리콘 그레이',
                'chrome' => '크롬', 'mesh' => '어두운 홈', 'red' => '온수 표시', 'blue' => '냉수 표시' }
      g = d.entities.add_group
      data['parts'].each do |mk, polys|
        m = mat(model, "#{sp[:name]}_#{names[mk] || mk}", data['colors'][mk] || [180, 180, 176])
        mesh = Geom::PolygonMesh.new
        polys.each { |poly| mesh.add_polygon(poly.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM) }) }
        g.entities.add_faces_from_mesh(mesh, 0, m, m)
      end
      # 각진 모서리 선만 남기고, 둥글게 이어지는 곳의 선은 숨긴다
      g.entities.grep(Sketchup::Edge).each do |ed|
        fs = ed.faces
        next unless fs.size == 2 && (fs[0].normal % fs[1].normal).abs > 0.5
        ed.soft = true
        ed.smooth = true
      end
      g.name = sp[:name]
      d.description = "#{sp[:name]} / 높이 #{sp[:h].round} · 토수 거리 #{sp[:reach].round} / 원점 = 베이스 바닥 중심, 싱크 쪽이 앞"
      d.set_attribute(DICT, 'item', 'faucet')
      d.set_attribute(DICT, 'fver', 4)
      d
    end

    # 아이렌 LED 시계 벽등 컴포넌트 (원점 = 벽면의 시계 중심. 벽 = XZ 면, 방 쪽 = -y). 모양은 clock_iren.json
    def self.clock_definition(model)
      name = '아이렌 LED 시계 벽등'
      d, fresh = take(model, name, 1)
      return d unless fresh
      require 'json'
      dir = File.dirname(__FILE__)
      path = File.join(dir, 'clock_iren.json')
      raise '시계 벽등 모양 파일이 없습니다.' unless File.exist?(path)
      data = JSON.parse(File.read(path, encoding: 'UTF-8'))
      names = { 'white' => '화이트 철재', 'led' => 'LED 발광 띠', 'brass' => '황동 축', 'screw' => '나사', 'wood' => '월넛 바늘', 'glow' => '불빛 번짐' }
      tex = { 'wood' => 'clock_walnut.jpg', 'glow' => 'clock_glow.png' }
      g = d.entities.add_group
      data['parts'].each do |mk, polys|
        m = mat(model, "다빈_시계벽등_#{names[mk] || mk}", data['colors'][mk] || [245, 245, 243])
        mesh = Geom::PolygonMesh.new
        polys.each { |poly| mesh.add_polygon(poly.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM) }) }
        g.entities.add_faces_from_mesh(mesh, 0, m, m)
      end
      # 각진 모서리 선만 남기고, 둥글게 이어지는 곳의 선은 숨긴다
      g.entities.grep(Sketchup::Edge).each do |ed|
        fs = ed.faces
        next unless fs.size == 2 && (fs[0].normal % fs[1].normal).abs > 0.5
        ed.soft = true
        ed.smooth = true
      end
      g.name = '시계 벽등'
      # 바늘(나뭇결)과 불빛 번짐(투명 그림)은 그림 자리를 맞춰서 입힌다
      glow = d.entities.add_group
      (data['mapped'] || {}).each do |mk, list|
        m = mat(model, "다빈_시계벽등_#{names[mk] || mk}", data['colors'][mk] || [245, 245, 243])
        tf = File.join(dir, tex[mk].to_s)
        m.texture = tf if tex[mk] && File.exist?(tf) && m.texture.nil?
        ents = mk == 'glow' ? glow.entities : g.entities
        list.each do |pts, uvs|
          p3 = pts.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM) }
          f = begin
            ents.add_face(p3)
          rescue StandardError
            nil
          end
          next unless f
          map = []
          p3.each_with_index { |q, i| map << q << Geom::Point3d.new(uvs[i][0], uvs[i][1], 0) }
          [true, false].each do |front|
            begin
              f.position_material(m, map.first(8), front)
            rescue StandardError
              begin
                f.position_material(m, map.first(6), front)
              rescue StandardError
                front ? f.material = m : f.back_material = m
              end
            end
          end
        end
      end
      glow.entities.grep(Sketchup::Edge).each { |ed| ed.hidden = true }
      glow.casts_shadows = false
      glow.receives_shadows = false
      glow.name = '시계 벽등 불빛'
      d.description = '아이렌 LED 시계 벽등 원형 / 링 Φ250 · 높이 300 · 두께 48 / 원점 = 벽면의 시계 중심'
      d.set_attribute(DICT, 'wall', 'clock')
      d
    end

    # 사각 멀티 매입등 컴포넌트 (원점 = 천장면의 등 중심. 프레임만 아래로 나오고 나머지는 천장 속으로)
    def self.multi_definition(model)
      key = DabinLight.multi_model; sp = DabinLight.multi_specs[key]
      name = sp[:name]
      d, fresh = take(model, name, 1)
      return d unless fresh
      require 'json'
      path = File.join(File.dirname(__FILE__), "multi_#{key}.json")
      raise '멀티 매입등 모양 파일이 없습니다.' unless File.exist?(path)
      data = JSON.parse(File.read(path, encoding: 'UTF-8'))
      names = { 'frame' => '프레임 화이트', 'black' => '내부 블랙', 'ring' => '렌즈링', 'lens' => '렌즈', 'body' => '본체 블랙' }
      g = d.entities.add_group
      data['parts']['light'].each do |mk, polys|
        m = mat(model, "다빈_멀티매입_#{names[mk] || mk}", data['colors'][mk] || [245, 245, 243])
        mesh = Geom::PolygonMesh.new
        polys.each { |poly| mesh.add_polygon(poly.map { |q| Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM) }) }
        g.entities.add_faces_from_mesh(mesh, 0, m, m)
      end
      # 각진 모서리 선만 남기고, 둥글게 이어지는 곳의 선은 숨긴다
      g.entities.grep(Sketchup::Edge).each do |ed|
        fs = ed.faces
        next unless fs.size == 2 && (fs[0].normal % fs[1].normal).abs > 0.5
        ed.soft = true
        ed.smooth = true
      end
      g.name = sp[:name]
      # 중심 잡는 십자선 (천장 속 윗면 위)
      zt = (sp[:up] + 1.0) * MM; hx = sp[:w] / 2.0 * MM; hy = sp[:d] / 2.0 * MM
      d.entities.add_line([-hx, 0, zt], [hx, 0, zt])
      d.entities.add_line([0, -hy, zt], [0, hy, zt])
      d.description = "#{sp[:name]} / 프레임 #{sp[:w].round}×#{sp[:d].round} · 타공 #{sp[:hw].round}×#{sp[:hd].round} / 원점 = 천장면의 등 중심"
      d.set_attribute(DICT, 'light', 'multi')
      d.set_attribute(DICT, 'hole_w', sp[:hw])
      d.set_attribute(DICT, 'hole_d', sp[:hd])
      d
    end

    # 호른형 다운라이트 컴포넌트 (원점 = 타공 중심, z 0 = 천장 마감면. 테는 아래로, 몸통은 천장 속으로)
    def self.definition(model)
      return multi_definition(model) if DabinLight.kind == 'multi'
      return fan_definition(model) if DabinLight.kind == 'fan'
      return ac_definition(model) if DabinLight.kind == 'ac'
      return edge_definition(model) if DabinLight.edgelike?
      return pend_definition(model) if DabinLight.kind == 'pend'
      sz = DabinLight.size; s = DabinLight.spec; black = DabinLight.color == 'black'
      spot = DabinLight.beam == 'spot'
      name = "호른형 다운라이트 #{sz}인치 #{spot ? '집중형' : '확산형'} #{black ? '블랙' : '화이트'}"
      d, fresh = take(model, name, 2)
      unless fresh
        d.set_attribute(DICT, 'hole', s[:hole])
        return d
      end
      e = d.entities
      body = black ? mat(model, '다빈_조명기구_블랙', [34, 34, 36]) : mat(model, '다빈_조명기구', [250, 250, 250])
      glow = mat(model, '다빈_조명빛', [255, 246, 225])
      cap = mat(model, '다빈_조명뒷캡', [205, 207, 210])
      n = horn_points(s).size - 1
      # 1) 본체: 테 + 호른 반사판 + 몸통 (한 덩어리)
      lathe(e, body_profile(s), body, (1..n).to_a + [n + 1, n + 2, n + 3], '본체(테+호른 반사판)')
      # 2) 확산 커버: 호른 목에 끼워진 유백색 볼록 커버
      r = s[:throat_r]; tz = s[:throat_z]; m = 8
      if spot
        # 집중형: 확산 커버 없이 호른 목 안쪽에 은색 반사 바닥과 노란 COB 칩이 그대로 보인다
        lathe(e, [[0, tz], [r, tz], [r, tz + 0.6], [0, tz + 0.6]], mat(model, '다빈_조명 반사판', [206, 208, 212]), [], '반사 바닥')
        cr = r * 0.46
        lathe(e, [[0, tz - 0.7], [cr, tz - 0.7], [cr, tz], [0, tz]], mat(model, '다빈_조명 COB칩', [255, 214, 92]), [], 'COB 칩')
      else
        bottom = (0..m).map { |i| [r * i / m.to_f, tz - 0.9 - 1.5 * Math.cos(Math::PI / 2 * i / m)] }
        lathe(e, bottom + [[r, tz + 0.6], [0, tz + 0.6]], glow, (0...m).to_a, '확산 커버')
      end
      # 3) 뒷캡
      sr = s[:sink_r]; st = s[:sink_top]; t0 = s[:top_z]
      lathe(e, [[0, t0], [sr, t0], [sr, st - 1.5], [sr - 1.5, st], [0, st]], cap, [], '뒷캡')
      d.description = "#{sz}인치 호른형 COB 다운라이트 #{spot ? '집중형' : '확산형'} / 외경 Φ#{(s[:flange_r] * 2).round} · 타공 Φ#{s[:hole].round} / 원점 = 천장 마감면 타공 중심"
      d.set_attribute(DICT, 'light', 'down')
      d.set_attribute(DICT, 'hole', s[:hole])
      d
    end

    # 천장 면에 둥근 타공을 낸다
    def self.cut(hit, hole = DabinLight.hole)
      cx = hit[:pt].x.to_f; cy = hit[:pt].y.to_f; zc = hit[:pt].z.to_f
      cut_outline(hit, DabinLight.circle(hole / 2.0, DabinLight.segs(hole)).map { |q| Geom::Point3d.new(cx + q[0] * MM, cy + q[1] * MM, zc) })
    end

    # 천장 면에 주어진 둘레(모델 기준 점들) 모양의 구멍을 낸다. 둥근 타공도 네모 개구부도 이것으로 낸다
    def self.cut_outline(hit, world_pts)
      face = hit[:face]; inv = hit[:tr].inverse
      ents = face.parent.entities
      plane = face.plane
      cx = hit[:pt].x.to_f; cy = hit[:pt].y.to_f; zc = hit[:pt].z.to_f
      pts = world_pts.map { |q| q.transform(inv).project_to_plane(plane) }
      center = Geom::Point3d.new(cx, cy, zc).transform(inv).project_to_plane(plane)
      exp = 0.0
      pts.each_with_index { |a, i| b = pts[(i + 1) % pts.size]; exp += (a - center).cross(b - center).length.to_f / 2.0 }
      inner = begin
        ents.add_face(pts)
      rescue StandardError
        nil
      end
      how = '면 얹기'
      unless inner && inner.valid? && (inner.area.to_f - exp).abs < exp * 0.03
        how = '선 긋기'
        edges = ents.add_edges(pts + [pts.first]) || []
        cands = edges.select(&:valid?).flat_map(&:faces).uniq
        if cands.size < 2 && edges.first && edges.first.valid?
          edges.first.find_faces
          cands = edges.select(&:valid?).flat_map(&:faces).uniq
        end
        inner = cands.min_by { |f| (f.area.to_f - exp).abs }
        inner = nil if inner && (inner.area.to_f - exp).abs > exp * 0.03
      end
      raise '천장에 타공을 내지 못했습니다. 조명이 천장 면 밖으로 나가지 않는지 확인해 주세요.' unless inner
      inner.erase!
      if face.valid? && face.classify_point(center) == Sketchup::Face::PointInside
        raise "천장에 타공을 내지 못했습니다. (#{how})"
      end
      true
    end

    # 조명이 제자리에 있는지 아래에서 올려다봐 센다 (테두리 네 곳)
    def self.score(model, inst, cx, cy, zc)
      if DabinLight.kind == 'fan'
        rr = 40.0 * MM; below = 400.0 * MM; want = zc - 168.0 * MM; tol = 30.0 * MM   # 허브 아랫면
      elsif DabinLight.kind == 'multi'
        rr = 15.0 * MM; below = 20.0 * MM; want = zc + 8.0 * MM; tol = 14.0 * MM   # 프레임·셀 어디든
      elsif DabinLight.kind == 'pend'
        h = DabinLight.pend_specs[DabinLight.pend_model][:h]
        rr = 5.0 * MM; below = (h + 100.0) * MM; want = zc - h / 2.0 * MM; tol = (h / 2.0 + 30.0) * MM   # 등 어디든 걸리면 된다
      elsif DabinLight.edgelike?
        rr = 50.0 * MM; below = 200.0 * MM; want = zc - DabinLight.edge_specs[DabinLight.edge_model][:h] * MM; tol = 12.0 * MM   # 확산커버
      elsif DabinLight.kind == 'ac'
        rr = 60.0 * MM; below = 200.0 * MM; want = zc - DabinLight.ac_specs[DabinLight.ac_model][:t] * MM; tol = 20.0 * MM   # 판넬 아랫면
      else
        sp = DabinLight.spec
        rr = (sp[:mouth_r] + sp[:flange_r] - 0.6) / 2.0 * MM
        below = 20.0 * MM; want = zc - sp[:flange_t] * MM; tol = 1.0 * MM
      end
      n = 0
      [[1, 0], [-1, 0], [0, 1], [0, -1]].each do |dx, dy|
        r = model.raytest([Geom::Point3d.new(cx + dx * rr, cy + dy * rr, zc - below), Geom::Vector3d.new(0, 0, 1)], !DabinLight.see_hidden?)
        next unless r
        n += 1 if (r[0].z.to_f - want).abs < tol && (r[1] || []).include?(inst)
      end
      n
    end

    # 조명을 천장 그룹 밖(나란히)에 놓고, 자리가 어긋났으면 바로잡는다
    def self.place(model, hit)
      d = definition(model)
      cx = hit[:pt].x.to_f; cy = hit[:pt].y.to_f; zc = hit[:pt].z.to_f
      # 조명은 언제나 모델 맨 바깥에 따로 놓는다 (천장이 '천장 모음' 같은 그룹 안에 있어도 그 안으로 넣지 않는다)
      base = Geom::Transformation.new(Geom::Point3d.new(cx, cy, zc))
      if DabinLight.kind == 'ac' && DabinLight.ac_rot != 0
        base *= Geom::Transformation.rotation(ORIGIN, Z_AXIS, DabinLight.ac_rot * Math::PI / 180.0)
      elsif (DabinLight.edgelike? && DabinLight.edge_rot != 0) || (DabinLight.kind == 'multi' && DabinLight.multi_rot != 0) || (DabinLight.kind == 'pend' && DabinLight.pend_rot != 0)
        base *= Geom::Transformation.rotation(ORIGIN, Z_AXIS, Math::PI / 2.0)
      end
      inst = model.entities.add_instance(d, base)
      inst.set_attribute(DICT, 'light', DabinLight.kind)
      inst.set_attribute(DICT, 'temp', DabinLight.temp) if TEMP_KINDS.include?(DabinLight.kind.to_s)
      inst.set_attribute(DICT, 'beam', DabinLight.beam) if DabinLight.kind.to_s == 'down'
      inst.layer = model.layers['조명'] || model.layers.add('조명')
      et = model.edit_transform
      tries = [['그대로', base]]
      tries << ['되돌림', et.inverse * base] << ['옮김', et * base] unless et.identity?
      won = nil
      tries.each do |nm, t|
        inst.transformation = t
        sc = score(model, inst, cx, cy, zc)
        if sc >= 3
          won = "#{nm}(#{sc}/4)"
          break
        end
      end
      inst.transformation = base unless won
      [inst, won]
    end
  end

  # ---------------------------------------------------------------
  # 타공 맞추기: 다운라이트를 옮기거나 지우거나 복사하면, 천장의 타공도 따라가게 한다
  #   옮김 → 옛 구멍을 메우고 새 자리에 뚫는다 / 지움 → 구멍을 메운다 / 복사 → 새 자리에도 뚫는다
  # 모델 안에 "어느 조명이 어디에 구멍을 냈는지"를 적어 두고, 작업이 끝날 때마다 실제와 비교한다
  # ---------------------------------------------------------------
  module Holes
    # 적어 두는 한 줄: [번호, x, y, z, 둥근 타공 지름(mm), 네모 가로(mm), 네모 세로(mm), 네모가 돌아간 각(라디안)]
    #   둥근 타공(다운라이트)은 지름만, 네모 개구부(시스템에어컨 본체 자리)는 가로·세로·각을 쓴다
    def self.list(model)
      raw = model.get_attribute(DICT, 'holes', [])
      return [] unless raw.is_a?(Array)
      raw.select { |h| h.is_a?(Array) && h.size >= 5 }.map { |h| h.size >= 8 ? h : h[0, 5] + [0.0, 0.0, 0.0] }
    end

    def self.save(model, holes)
      model.set_attribute(DICT, 'holes', holes)
    end

    def self.new_id
      (Time.now.to_f * 1000).to_i % 2_000_000_000 + rand(1000)
    end

    # shape = [둥근 지름, 네모 가로, 네모 세로, 각]
    def self.register(model, inst, pt, shape)
      id = new_id
      inst.set_attribute(DICT, 'hole_id', id)
      save(model, list(model) + [[id, pt.x.to_f, pt.y.to_f, pt.z.to_f] + shape.map(&:to_f)])
    rescue StandardError => e
      DabinLight.log("타공 기록 오류: #{e.class}: #{e.message}")
    end

    # 이 컴포넌트가 천장에 내는 구멍 [둥근 지름, 네모 가로, 네모 세로] (구멍을 안 내는 것이면 nil)
    def self.base_shape(d)
      case d.get_attribute(DICT, 'light')
      when 'down'
        hole = d.get_attribute(DICT, 'hole')
        hole ||= (m = d.name.match(/(\d)인치/)) && DabinLight.specs[m[1]] ? DabinLight.specs[m[1]][:hole] : nil
        hole ? [hole.to_f, 0.0, 0.0] : nil
      when 'multi', 'rail', 'line'
        hw = d.get_attribute(DICT, 'hole_w'); hd = d.get_attribute(DICT, 'hole_d')
        hw && hd ? [0.0, hw.to_f, hd.to_f] : nil
      when 'ac'
        bw = d.get_attribute(DICT, 'ac_bw'); bd = d.get_attribute(DICT, 'ac_bd')
        unless bw && bd
          sp = DabinLight.ac_specs.values.find { |v| d.name.include?(v[:name]) }
          bw, bd = sp[:bw], sp[:bd] if sp
        end
        bw && bd ? [0.0, bw.to_f, bd.to_f] : nil
      end
    end

    # 구멍을 내는 모든 조명·에어컨. [조명, 중심(모델 기준), 구멍을 덮는 원의 지름(mm), shape]
    # 여러 번 복사된 그룹 안에 든 것은 건너뛴다
    def self.lights(model)
      out = []
      model.definitions.each do |d|
        bs = base_shape(d)
        next unless bs
        d.instances.each do |i|
          next unless i.valid?
          tr = i.transformation
          par = i.parent
          ok = true
          4.times do
            break if par.is_a?(Sketchup::Model)
            ins = par.respond_to?(:instances) ? par.instances : []
            if ins.size != 1
              ok = false
              break
            end
            tr = ins[0].transformation * tr
            par = ins[0].parent
          end
          next unless ok && par.is_a?(Sketchup::Model)
          xa = tr.xaxis
          ang = bs[1] > 0 ? Math.atan2(xa.y.to_f, xa.x.to_f) : 0.0
          cover = bs[0] > 0 ? bs[0] : Math.hypot(bs[1], bs[2])
          out << [i, tr.origin, cover, bs + [ang]]
        end
      end
      out
    end

    # 모든 조명(다운라이트·실링팬)의 중심 (모델 기준). '천장 모음' 같은 그룹 안에 들어 있어도 찾는다
    def self.centers(model)
      out = []
      model.definitions.each do |d|
        next unless d.get_attribute(DICT, 'light')
        d.instances.each do |i|
          next unless i.valid? && !i.hidden?
          tr = i.transformation
          par = i.parent
          ok = true
          4.times do
            break if par.is_a?(Sketchup::Model)
            ins = par.respond_to?(:instances) ? par.instances : []
            if ins.size != 1
              ok = false
              break
            end
            tr = ins[0].transformation * tr
            par = ins[0].parent
          end
          out << tr.origin if ok && par.is_a?(Sketchup::Model)
        end
      end
      out
    end

    # (x, y, z) 둘레의 천장 면을 찾는다. [면, 변환] 또는 nil  (구멍 바깥쪽 네 곳에서 올려다본다)
    def self.ceiling_near(model, x, y, z, rad)
      [[1, 0], [-1, 0], [0, 1], [0, -1]].each do |dx, dy|
        org = Geom::Point3d.new(x + dx * (rad + 3.0 * MM), y + dy * (rad + 3.0 * MM), z - 3.0 * MM)
        r = DabinLight.ray(model, org, Geom::Vector3d.new(0, 0, 1), true, false)
        next unless r && (r[0].z.to_f - z).abs < 1.0 * MM
        face = (r[1] || []).last
        next unless face.is_a?(Sketchup::Face)
        tr = Geom::Transformation.new
        r[1][0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
        ok = [Sketchup::Face::PointInside, Sketchup::Face::PointOnEdge, Sketchup::Face::PointOnVertex]
        tr = Geom::Transformation.new unless ok.include?(face.classify_point(r[0].transform(tr.inverse)))
        return [face, tr]
      end
      nil
    end

    # (x, y, z) 자리의 천장이 들어 있는 곳. [그 안의 것들, 변환] 또는 nil
    def self.container_at(model, x, y, z, rad)
      found = ceiling_near(model, x, y, z, rad)
      unless found
        r = DabinLight.ray(model, Geom::Point3d.new(x, y, z - 3.0 * MM), Geom::Vector3d.new(0, 0, 1), true, false)
        if r && (r[0].z.to_f - z).abs < 1.0 * MM && (r[1] || []).last.is_a?(Sketchup::Face)
          tr = Geom::Transformation.new
          r[1][0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
          found = [r[1].last, tr]
        end
      end
      found ? [found[0].parent.entities, found[1]] : nil
    rescue StandardError
      nil
    end

    def self.round?(shape)
      shape[0].to_f > 0
    end

    def self.none?(shape)
      shape[0].to_f <= 0 && (shape[1].to_f <= 0 || shape[2].to_f <= 0)
    end

    # 구멍 둘레의 점들 (모델 기준)
    def self.outline(x, y, z, shape)
      if round?(shape)
        DabinLight.circle(shape[0] / 2.0, DabinLight.segs(shape[0])).map { |q| Geom::Point3d.new(x + q[0] * MM, y + q[1] * MM, z) }
      else
        a = shape[1] / 2.0 * MM; b = shape[2] / 2.0 * MM
        c = Math.cos(shape[3].to_f); sn = Math.sin(shape[3].to_f)
        [[-a, -b], [a, -b], [a, b], [-a, b]].map { |u, v| Geom::Point3d.new(x + u * c - v * sn, y + u * sn + v * c, z) }
      end
    end

    def self.area(shape)
      round?(shape) ? Math::PI * (shape[0] / 2.0 * MM)**2 : shape[1] * MM * shape[2] * MM
    end

    # 구멍을 다 덮는 원의 반지름
    def self.cover_rad(shape)
      (round?(shape) ? shape[0] / 2.0 : Math.hypot(shape[1], shape[2]) / 2.0) * MM
    end

    # 천장 안에서 그 자리·그 모양의 구멍 테두리를 찾는다 (광선을 쓰지 않고 모양으로 찾는다). [천장 면, 테두리]
    def self.find_hole(ents, tr, x, y, z, shape)
      inv = tr.inverse
      c = Geom::Point3d.new(x, y, z).transform(inv)
      if round?(shape)
        rad = shape[0] / 2.0 * MM
        test = lambda { |vs| vs.size >= 8 && vs.all? { |v| (v.position.distance(c).to_f - rad).abs < 2.0 * MM } }
      else
        corners = outline(x, y, z, shape).map { |q| q.transform(inv) }
        test = lambda do |vs|
          vs.size >= 4 && vs.all? { |v| corners.any? { |q| v.position.distance(q).to_f < 2.0 * MM } } &&
            corners.all? { |q| vs.any? { |v| v.position.distance(q).to_f < 2.0 * MM } }
        end
      end
      ents.grep(Sketchup::Face).each do |f|
        next unless f.valid?
        f.loops.each do |lp|
          next if lp.outer?
          return [f, lp] if test.call(lp.vertices)
        end
      end
      nil
    end

    # 구멍 메우기. 두 가지 방법이 있다.
    #   :erase = 구멍 둘레 선만 지운다 (스케치업은 구멍의 둘레 선을 지우면 그 면이 다시 막힌다). 흔적이 안 남는 제대로 된 방법.
    #            지운 뒤 천장 면이 멀쩡한지 확인하고, 천장이 사라졌으면 :lost 를 돌려준다 (부른 쪽에서 작업 전체를 되돌린다)
    #   :patch = 천장은 손대지 않고, 구멍 자리에 같은 색의 덮개 면을 따로(그룹으로) 놓는다. 둘레 선은 숨긴다
    # conts = 고치기 전에 미리 찾아 둔 천장들
    def self.heal(model, h, conts = [], mode = :erase)
      _id, x, y, z = h
      shape = h[4, 4]
      return '구멍 없었음' if none?(shape)
      list = conts.dup
      if list.empty?
        one = container_at(model, x, y, z, cover_rad(shape))
        list << one if one
      end
      return '천장 없음' if list.empty?
      list.each do |ents, tr|
        next unless ents.respond_to?(:grep)
        hit = find_hole(ents, tr, x, y, z, shape)
        next unless hit
        ceil, lp = hit
        c = Geom::Point3d.new(x, y, z).transform(tr.inverse)
        pts = lp.vertices.map(&:position)
        if mode == :erase
          # 구멍 바로 바깥의 천장 위 한 점: 지운 뒤에도 이 점이 천장 면 안에 있어야 한다
          rr = cover_rad(shape)
          probe = [[1, 0], [-1, 0], [0, 1], [0, -1]].map { |dx, dy| Geom::Point3d.new(c.x + dx * (rr + 4.0 * MM), c.y + dy * (rr + 4.0 * MM), c.z) }
                                                 .find { |q| ceil.classify_point(q) == Sketchup::Face::PointInside }
          return '메우기 건너뜀(천장 확인점 없음)' unless probe
          ents.erase_entities(lp.edges.to_a)
          on = lambda do |q|
            ents.grep(Sketchup::Face).any? do |f|
              next false unless f.valid?
              pl = f.plane
              next false if (pl[0] * q.x + pl[1] * q.y + pl[2] * q.z + pl[3]).abs > 0.5 * MM
              f.classify_point(q) == Sketchup::Face::PointInside
            end
          end
          return :lost unless on.call(probe)
          return on.call(c) ? '메움' : '메우기 실패(선은 지워졌는데 구멍이 남음)'
        end
        g = ents.add_group
        f = g.entities.add_face(pts)
        unless f
          g.erase! if g.valid?
          return '메우기 실패(덮개 면이 안 생김)'
        end
        f.reverse! if (f.normal % ceil.normal) < 0
        f.material = ceil.material
        f.back_material = ceil.back_material
        g.entities.grep(Sketchup::Edge).each { |ed| ed.hidden = true }
        g.name = '타공 덮개'
        g.layer = ceil.layer
        g.set_attribute(DICT, 'patch', true)
        return '메움(덮개)'
      end
      '구멍 없음'
    rescue StandardError => e
      "메우기 오류 #{e.message}"
    end

    # 그 자리에 놓여 있는 타공 덮개를 치운다 (같은 자리에 다시 뚫을 때)
    def self.clear_patches(ents, tr, pt, shape)
      c = Geom::Point3d.new(pt.x, pt.y, pt.z).transform(tr.inverse)
      rr = cover_rad(shape)
      ents.grep(Sketchup::Group).each do |g|
        next unless g.valid? && g.get_attribute(DICT, 'patch')
        g.erase! if g.bounds.center.distance(c).to_f < rr + g.bounds.diagonal.to_f / 2.0
      end
    rescue StandardError
      nil
    end

    # 새 자리에 뚫기. 미리 찾아 둔 천장들 가운데 그 점을 품은 가로 면을 찾아 뚫는다
    def self.cut_at(model, pt, shape, conts = [])
      pts = outline(pt.x.to_f, pt.y.to_f, pt.z.to_f, shape)
      conts.each do |ents, tr|
        next unless ents.respond_to?(:grep)
        clear_patches(ents, tr, pt, shape)
        return true if find_hole(ents, tr, pt.x.to_f, pt.y.to_f, pt.z.to_f, shape)   # 덮개를 치웠더니 같은 구멍이 이미 있다
        c = Geom::Point3d.new(pt.x, pt.y, pt.z).transform(tr.inverse)
        face = ents.grep(Sketchup::Face).find do |f|
          next false unless f.valid?
          nw = f.normal.transform(tr)
          next false unless nw.length.to_f > 1.0e-9 && (nw.z.to_f / nw.length.to_f).abs > 0.95
          pl = f.plane
          next false if (pl[0] * c.x + pl[1] * c.y + pl[2] * c.z + pl[3]).abs > 1.0 * MM
          f.classify_point(c.project_to_plane(pl)) == Sketchup::Face::PointInside
        end
        next unless face
        Builder.cut_outline({ face: face, tr: tr, pt: Geom::Point3d.new(pt.x, pt.y, pt.z) }, pts)
        return true
      end
      one = container_at(model, pt.x.to_f, pt.y.to_f, pt.z.to_f, cover_rad(shape))
      return nil unless one
      return nil if conts.any? { |cc| cc[0] == one[0] }
      cut_at(model, pt, shape, [one])
    rescue StandardError => e
      DabinLight.log("새 타공 실패: #{e.message}")
      nil
    end

    def self.same?(h, o, shape)
      return false unless (h[1] - o.x.to_f).abs < 0.3 * MM && (h[2] - o.y.to_f).abs < 0.3 * MM && (h[3] - o.z.to_f).abs < 0.3 * MM
      return true if none?(h[4, 4])            # 천장이 없어 구멍 없이 자리만 적어 둔 것
      return false unless (h[4] - shape[0]).abs < 0.5 && (h[5] - shape[1]).abs < 0.5 && (h[6] - shape[2]).abs < 0.5
      return true if round?(shape)
      d = (h[7] - shape[3]) % Math::PI          # 네모는 반 바퀴 돌아도 같은 구멍
      [d, Math::PI - d].min < 0.01
    end

    # 적어 둔 구멍과 실제 조명 위치를 비교해 맞춘다
    def self.sync(model, retry_ok = true)
      return if @busy
      @mode ||= :erase
      holes = list(model)
      ls = lights(model)
      return if holes.empty? && ls.none? { |i, _, _, _| i.get_attribute(DICT, 'hole_id').nil? }
      todo = []
      used = {}
      keep = []
      holes.each do |h|
        mine = ls.select { |i, _, _, _| i.get_attribute(DICT, 'hole_id') == h[0] && !used[i] }
        if mine.empty?
          todo << [:heal, h]
          next
        end
        owner = mine.min_by { |_, o, _, _| (o.x.to_f - h[1])**2 + (o.y.to_f - h[2])**2 + (o.z.to_f - h[3])**2 }
        used[owner[0]] = true
        if same?(h, owner[1], owner[3])
          keep << h
        else
          todo << [:heal, h] << [:cut, owner, h[0]]
        end
      end
      ls.each { |l| todo << [:cut, l, nil] unless used[l[0]] }     # 복사했거나 아직 적히지 않은 것
      return if todo.empty?
      @busy = true
      # 모델을 고치기 전에, 손댈 자리들의 천장을 먼저 다 찾아 둔다 (고치는 도중에는 광선이 천장을 못 찾는 일이 있다)
      conts = []
      todo.each do |kind, a, _|
        one = if kind == :heal
                none?(a[4, 4]) ? nil : container_at(model, a[1], a[2], a[3], cover_rad(a[4, 4]))
              else
                container_at(model, a[1].x.to_f, a[1].y.to_f, a[1].z.to_f, cover_rad(a[3]))
              end
        conts << one if one && conts.none? { |c| c[0] == one[0] }
      end
      model.start_operation('조명 타공 맞추기', false, false, true)
      notes = []
      lost = false
      todo.each do |kind, a, id|
        if kind == :heal
          r = heal(model, a, conts, @mode)
          if r == :lost
            lost = true
            break
          end
          notes << r
        else
          inst, o, _cover, shape = a
          id ||= new_id
          inst.set_attribute(DICT, 'hole_id', id)
          if cut_at(model, o, shape, conts)
            keep << [id, o.x.to_f, o.y.to_f, o.z.to_f] + shape
            notes << '뚫음'
          else
            keep << [id, o.x.to_f, o.y.to_f, o.z.to_f, 0.0, 0.0, 0.0, 0.0]   # 천장이 없는 자리: 구멍 없이 자리만 적어 둔다
            notes << '천장 없어 안 뚫음'
          end
        end
      end
      if lost
        # 둘레 선을 지웠더니 천장 면이 사라졌다. 이번 작업을 통째로 되돌리고, 앞으로는 덮개 방식으로 메운다
        model.abort_operation
        @mode = :patch
        @busy = false
        DabinLight.log('타공 맞추기: 선 지우기 방식은 천장이 사라져 되돌림 → 덮개 방식으로 바꿈')
        return retry_ok ? sync(model, false) : nil
      end
      save(model, keep)
      model.commit_operation
      DabinLight.log("타공 맞추기(#{@mode == :erase ? '선 지우기' : '덮개'}): #{notes.join(', ')}")
    rescue StandardError => e
      model.abort_operation
      DabinLight.log("타공 맞추기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
    ensure
      @busy = false
    end

    # 작업이 끝날 때마다 잠깐 뒤에 한 번 맞춘다 (연달아 일어나는 작업은 한 번으로 묶는다)
    def self.schedule(model)
      return if @busy
      UI.stop_timer(@timer) if @timer
      @timer = UI.start_timer(0.15, false) do
        @timer = nil
        sync(model) if model.valid?
      end
    end

    class Watch < Sketchup::ModelObserver
      def onTransactionCommit(model)
        DabinLight::Holes.schedule(model)
      end
    end

    class AppWatch < Sketchup::AppObserver
      def onNewModel(model)
        DabinLight::Holes.attach(model)
      end

      def onOpenModel(model)
        DabinLight::Holes.attach(model)
      end
    end

    def self.attach(model)
      $dabin_light_watch ||= {}
      old = $dabin_light_watch[model.object_id]
      model.remove_observer(old) if old
      w = Watch.new
      model.add_observer(w)
      $dabin_light_watch[model.object_id] = w
    rescue StandardError => e
      DabinLight.log("감시 붙이기 오류: #{e.class}: #{e.message}")
    end

    def self.start
      Sketchup.remove_observer($dabin_light_app) if $dabin_light_app
      $dabin_light_app = AppWatch.new
      Sketchup.add_observer($dabin_light_app)
      attach(Sketchup.active_model) if Sketchup.active_model
    end
  end

  # ---------------------------------------------------------------
  # 도구
  # ---------------------------------------------------------------
  # ---------------------------------------------------------------
  # 시계 벽등 넣기: 벽 면에 마우스를 올리면 미리보기가 뜨고, 클릭하면 그 자리에 붙는다
  # ---------------------------------------------------------------
  class WallTool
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
      help
    end

    def help
      Sketchup.status_text = "#{DabinLight.label}: 벽에 마우스를 올리고 클릭하세요. 클릭할 때마다 하나씩 넣습니다. 가이드선·끝점에 붙습니다."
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

    # 마우스 아래의 벽 면 → 시계가 놓일 자리 (모델 기준 변환). 벽이 아니면 nil
    def find(view)
      f = @ip.face
      return nil unless f
      tr = @ip.transformation
      n = f.normal.transform(tr)
      return nil if n.length.to_f <= 0
      n.normalize!
      return nil if n.z.abs > 0.2
      n = Geom::Vector3d.new(n.x, n.y, 0)
      n.normalize!
      base = f.vertices[0].position.transform(tr)
      pt = @ip.position.project_to_plane([base, n])
      n.reverse! if n % pt.vector_to(view.camera.eye) < 0
      y = n.reverse
      x = y * Z_AXIS
      Geom::Transformation.axes(pt, x, y, Z_AXIS)
    rescue StandardError => e
      DabinLight.log("시계 벽 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    def onMouseMove(_flags, x, y, view)
      @ip.pick(view, x, y)
      @hit = find(view)
      view.invalidate
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @hit
        [[-300, -60, -300], [300, 0, 300]].each { |q| bb.add(Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM).transform(@hit)) }
      end
      bb
    end

    # 미리보기: 세로 몸체(파란 네모) + 둥근 링(파란 원) + 바늘 두 개(10시 10분) + 불빛(노란 원)
    def draw(view)
      @ip.draw(view) if @ip && @ip.display?
      return unless @hit
      at = lambda { |px, pz, out| Geom::Point3d.new(px * MM, -out * MM, pz * MM).transform(@hit) }
      ring = lambda { |r, out| (0...48).map { |i| a = 2 * Math::PI * i / 48; at.call(r * Math.cos(a), r * Math.sin(a), out) } }
      blue = Sketchup::Color.new(30, 90, 200)
      view.line_stipple = ''
      view.drawing_color = Sketchup::Color.new(255, 205, 90, 110)
      view.draw(GL_POLYGON, ring.call(116.0, 26.0))
      view.drawing_color = Sketchup::Color.new(245, 245, 245, 220)
      view.draw(GL_POLYGON, [[-36, -150], [36, -150], [36, 150], [-36, 150]].map { |q| at.call(q[0], q[1], 27.0) })
      view.line_width = 2
      view.drawing_color = blue
      view.draw(GL_LINE_LOOP, [[-36, -150], [36, -150], [36, 150], [-36, 150]].map { |q| at.call(q[0], q[1], 27.0) })
      view.line_width = 4
      view.draw(GL_LINE_LOOP, ring.call(125.0, 48.0))
      view.drawing_color = Sketchup::Color.new(112, 72, 46)
      hands = []
      [[305.0, 62.0], [60.0, 92.0]].each do |ang, len|
        a = ang * Math::PI / 180.0
        hands << at.call(0, 0, 40.0) << at.call(Math.sin(a) * len, Math.cos(a) * len, 40.0)
      end
      view.draw(GL_LINES, hands)
      sc = view.screen_coords(@hit.origin)
      view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), DabinLight.label)
    end

    def onLButtonDown(_flags, x, y, view)
      @ip.pick(view, x, y)
      tr = find(view)
      unless tr
        UI.beep
        Sketchup.status_text = '벽 면에 마우스를 올린 뒤 클릭하세요.'
        return
      end
      model = view.model
      model.start_operation('시계 벽등 넣기', true)
      begin
        d = Builder.clock_definition(model)
        inst = model.active_entities.add_instance(d, model.edit_transform.inverse * tr)
        inst.set_attribute(DICT, 'wall', 'clock')
        inst.layer = model.layers['조명'] || model.layers.add('조명')
        model.commit_operation
        o = tr.origin
        DabinLight.log("넣기: #{DabinLight.label} | 벽 자리 #{[o.x, o.y, o.z].map { |v| (v.to_f * 25.4).round }.inspect}")
      rescue StandardError => e
        model.abort_operation
        DabinLight.log("시계 넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.messagebox("시계 벽등을 넣지 못했습니다.\n#{e.message}")
      end
      view.invalidate
    end
  end

  # ---------------------------------------------------------------
  # 수전 넣기: 상판(위를 보는 면)에 마우스를 올리면 미리보기가 뜨고, 클릭하면 그 자리에 놓인다. Tab = 90도씩 돌리기
  # ---------------------------------------------------------------
  class FaucetTool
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
      help
    end

    def help
      Sketchup.status_text = "#{DabinLight.label}: 상판 위에 마우스를 올리고 클릭하세요. Tab = 90도씩 돌리기 (주황 화살표가 물 나오는 쪽). 가이드선·끝점에 붙습니다."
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
      Sketchup.write_default(DICT, 'faucet_rot', (DabinLight.faucet_rot + 90) % 360)
      @hit = find if @ip
      view.invalidate
      true
    end

    # 마우스 아래의 위를 보는 면 → 수전이 놓일 자리 (모델 기준 변환). 상판이 아니면 nil
    def find
      f = @ip.face
      return nil unless f
      tr = @ip.transformation
      n = f.normal.transform(tr)
      return nil if n.length.to_f <= 0
      n.normalize!
      return nil if n.z.abs < 0.8
      base = f.vertices[0].position.transform(tr)
      pt = @ip.position.project_to_plane([base, Z_AXIS])
      Geom::Transformation.new(pt) * Geom::Transformation.rotation(ORIGIN, Z_AXIS, DabinLight.faucet_rot * Math::PI / 180.0)
    rescue StandardError => e
      DabinLight.log("수전 자리 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    def onMouseMove(_flags, x, y, view)
      @ip.pick(view, x, y)
      @hit = find
      view.invalidate
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @hit
        [[-450, -450, 0], [450, 450, 450]].each { |q| bb.add(Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM).transform(@hit)) }
      end
      bb
    end

    # 미리보기: 베이스·핸들 자리(파란 선), 토수관과 헤드(회색), 물 나오는 쪽(주황 화살표 + 글자)
    def draw(view)
      @ip.draw(view) if @ip && @ip.display?
      return unless @hit
      sp = DabinLight.faucet_specs[DabinLight.faucet_model]
      at = lambda { |px, py, pz| Geom::Point3d.new(px * MM, py * MM, pz * MM).transform(@hit) }
      ring = lambda { |cx, cy, r| (0...32).map { |i| a = 2 * Math::PI * i / 32; at.call(cx + r * Math.cos(a), cy + r * Math.sin(a), 1.0) } }
      rect = lambda { |x0, x1, y0, y1, z| [[x0, y0], [x1, y0], [x1, y1], [x0, y1]].map { |q| at.call(q[0], q[1], z) } }
      blue = Sketchup::Color.new(30, 90, 200)
      orange = Sketchup::Color.new(240, 120, 20)
      view.line_stipple = ''
      foot = sp[:r] ? ring.call(0.0, 0.0, sp[:r]) : rect.call(sp[:base][0], sp[:base][1], sp[:base][2], sp[:base][3], 1.0)
      view.drawing_color = Sketchup::Color.new(40, 110, 230, 80)
      view.draw(GL_POLYGON, foot)
      view.line_width = 3
      view.drawing_color = blue
      view.draw(GL_LINE_LOOP, foot)
      view.line_width = 1
      (sp[:extra] || []).each do |e|
        view.draw(GL_LINE_LOOP, e[0] == :circle ? ring.call(e[1], e[2], e[3]) : rect.call(e[1], e[2], e[3], e[4], 1.0))
      end
      # 토수관: 위로 올라갔다가 싱크 쪽으로
      top = sp[:h] - 70.0
      view.line_width = 4
      view.drawing_color = Sketchup::Color.new(110, 120, 135)
      view.draw(GL_LINE_STRIP, [at.call(sp[:sx], sp[:sy], 0.0), at.call(sp[:sx], sp[:sy], top), at.call(sp[:sx], sp[:yh], top)])
      hx, hy = sp[:head]
      view.line_width = 2
      view.draw(GL_LINE_LOOP, rect.call(sp[:sx] - hx, sp[:sx] + hx, sp[:yh] - hy, sp[:yh] + hy, top))
      # 물 나오는 쪽
      view.line_width = 3
      view.drawing_color = orange
      a0 = at.call(sp[:sx], sp[:yh], 1.0); a1 = at.call(sp[:sx], sp[:yh] - 150.0, 1.0)
      view.draw(GL_LINES, [at.call(sp[:sx], sp[:sy] - 40.0, 1.0), a1, a1, at.call(sp[:sx] - 40.0, sp[:yh] - 95.0, 1.0), a1, at.call(sp[:sx] + 40.0, sp[:yh] - 95.0, 1.0)])
      view.line_stipple = '-'
      view.line_width = 1
      view.draw(GL_LINES, [a0, at.call(sp[:sx], sp[:yh], top)])
      view.line_stipple = ''
      tp = view.screen_coords(a1)
      begin
        view.draw_text(Geom::Point3d.new(tp.x + 10, tp.y - 8, 0), '물 나오는 쪽', color: orange, size: 12, bold: true)
      rescue StandardError
        view.draw_text(Geom::Point3d.new(tp.x + 10, tp.y - 8, 0), '물 나오는 쪽')
      end
      sc = view.screen_coords(@hit.origin)
      view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), DabinLight.label)
    end

    def onLButtonDown(_flags, x, y, view)
      @ip.pick(view, x, y)
      tr = find
      unless tr
        UI.beep
        Sketchup.status_text = '상판처럼 위를 보는 면에 마우스를 올린 뒤 클릭하세요.'
        return
      end
      model = view.model
      model.start_operation('수전 넣기', true)
      begin
        d = Builder.faucet_definition(model)
        inst = model.active_entities.add_instance(d, model.edit_transform.inverse * tr)
        inst.set_attribute(DICT, 'item', 'faucet')
        model.commit_operation
        o = tr.origin
        DabinLight.log("넣기: #{DabinLight.label} | 자리 #{[o.x, o.y, o.z].map { |v| (v.to_f * 25.4).round }.inspect} | 방향 #{DabinLight.faucet_rot}")
      rescue StandardError => e
        model.abort_operation
        DabinLight.log("수전 넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.messagebox("수전을 넣지 못했습니다.\n#{e.message}")
      end
      view.invalidate
    end
  end

  class LightTool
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
    @@hold = nil

    def activate
      # 시계 벽등은 벽에 붙이는 것이라 벽용 도구로 넘긴다
      if DabinLight.kind == 'clock'
        UI.start_timer(0.01, false) { Sketchup.active_model.select_tool(DabinLight::WallTool.new) }
        @hit = nil
        return
      end
      # 수전은 상판 위에 놓는 것이라 수전용 도구로 넘긴다
      if DabinLight.kind == 'faucet'
        UI.start_timer(0.01, false) { Sketchup.active_model.select_tool(DabinLight::FaucetTool.new) }
        @hit = nil
        return
      end
      @hit = nil
      @hold = @@hold
      @@hold = nil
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
      if DabinLight.batch?
Sketchup.status_text = if DabinLight.batch_mode == 2
                                 "#{DabinLight.label}: 일자 배치 — 마우스 자리(가이드선에 자석처럼 붙음)가 첫 조명이고, 거기서 한쪽으로만 #{DabinLight.batch_n}개가 늘어납니다. ↑↓ = 간격 (Shift = 10 단위). Tab = 늘어나는 방향 돌리기. 클릭하면 한 번에 넣습니다."
                               else
                                 "#{DabinLight.label}: 묶음 배치 — 마우스 자리가 첫 조명이고 같은 치수로 나머지 귀퉁이에도 놓입니다. 가이드선 교차점(중심 표시)에 마우스를 대면 거기에 붙어 그 중심 기준으로 놓이고, ↑↓ = 벌리기·줄이기 · ←→ = 묶음 안 간격. 그 밖에는 ↑↓ = 간격 (Shift = 10 단위). Tab = 줄 방향. 클릭하면 한 번에 넣습니다."
                               end
        return
      end
      extra = %w[ac edge equip multi pend].include?(DabinLight.kind) ? ' Tab = 90도씩 돌리기.' : ''
      Sketchup.status_text = "#{DabinLight.label}: 천장에 마우스를 올리고 클릭하세요. 클릭할 때마다 하나씩 넣습니다. #{DabinLight.kind == 'ac' ? '가이드선에' : '가이드선·옆 조명 줄에'} 자석처럼 붙습니다.#{extra}"
    end

    # 시스템에어컨: Tab 을 누를 때마다 90도씩 돈다
    def onKeyDown(key, _repeat, _flags, view)
      @shift = true if key == 16
      if [37, 38, 39, 40].include?(key) && DabinLight.batch? && %w[down multi].include?(DabinLight.kind)     # 방향키 = 간격 (↑ → 늘리기, ↓ ← 줄이기)
        return nudge_gap(key == 38 || key == 39, key == 37 || key == 39, view)
      end
      if key == 9 && DabinLight.batch_mode == 2 && DabinLight.batch? && %w[down multi].include?(DabinLight.kind)   # 일자: 늘어나는 쪽을 90도씩 돌린다
        Sketchup.write_default(DICT, 'line_dir', (DabinLight.line_dir + 1) % 4)
        view.invalidate
        return true
      end
      if key == 9 && DabinLight.kind == 'down' && DabinLight.batch?          # 묶음 배치: 줄 방향 바꾸기
        Sketchup.write_default(DICT, 'batch_dir', DabinLight.batch_dir == 'x' ? 'y' : 'x')
        view.invalidate
        return true
      end
      return unless key == 9 && %w[ac edge equip multi pend].include?(DabinLight.kind)
      if DabinLight.kind == 'multi'
        Sketchup.write_default(DICT, 'multi_rot', DabinLight.multi_rot == 90 ? 0 : 90)
      elsif DabinLight.edgelike?
        Sketchup.write_default(DICT, 'edge_rot', DabinLight.edge_rot == 90 ? 0 : 90)
      elsif DabinLight.kind == 'pend'
        Sketchup.write_default(DICT, 'pend_rot', DabinLight.pend_rot == 90 ? 0 : 90)
      else
        Sketchup.write_default(DICT, 'ac_rot', (DabinLight.ac_rot + 90) % 360)
      end
      show_help
      view.invalidate
      true
    end

    def onCancel(_reason, view)
      @hit = nil
      view.invalidate
    end

    def read_tr(face, tr, pt)
      ok = [Sketchup::Face::PointInside, Sketchup::Face::PointOnEdge, Sketchup::Face::PointOnVertex]
      [tr, Geom::Transformation.new].each do |t|
        return t if ok.include?(face.classify_point(pt.transform(t.inverse)))
      end
      tr
    rescue StandardError
      tr
    end

    def ceiling_at?(model, x, y, zc)
      r = DabinLight.ray(model, Geom::Point3d.new(x, y, zc - 3.0 * MM), Geom::Vector3d.new(0, 0, 1))
      !r.nil? && (r[0].z.to_f - zc).abs < 1.0 * MM
    end

    # 마우스 자리에서 천장이 끝나는 곳까지의 거리 [오른쪽, 왼쪽, 뒤, 앞]
    def reach(model, pt)
      cx = pt.x.to_f; cy = pt.y.to_f; zc = pt.z.to_f
      step = 150.0 * MM
      # 이미 뚫어 둔 조명 구멍은 천장이 끝난 곳으로 치지 않는다
      holes = Holes.lights(model).map { |_, o, hole| [o.x.to_f, o.y.to_f, o.z.to_f, (hole / 2.0 + 3.0) * MM] }
                   .select { |h| (h[2] - zc).abs < 5.0 * MM }
      solid = lambda do |x, y|
        ceiling_at?(model, x, y, zc) || holes.any? { |h| Math.hypot(x - h[0], y - h[1]) < h[3] }
      end
      eye = Geom::Point3d.new(cx, cy, zc - 30.0 * MM)
      [[1, 0], [-1, 0], [0, 1], [0, -1]].map do |dx, dy|
        # 1) 천장 바로 아래에서 옆으로 쏘아 벽(또는 가로막는 것)까지의 거리. 얇은 칸막이벽도 놓치지 않는다
        w = DabinLight.ray(model, eye, Geom::Vector3d.new(dx, dy, 0))
        wall = w ? eye.distance(w[0]).to_f : nil
        # 2) 천장 면이 끝나는 곳 (벽이 없는 쪽이나 등박스 같은 곳). 벽보다 먼 곳은 볼 필요가 없다
        lo = 0.0
        hi = nil
        (1..200).each do |i|
          dd = i * step
          break if wall && dd >= wall
          if solid.call(cx + dx * dd, cy + dy * dd)
            lo = dd
          else
            hi = dd
            break
          end
        end
        if hi
          9.times do
            mid = (lo + hi) / 2.0
            solid.call(cx + dx * mid, cy + dy * mid) ? (lo = mid) : (hi = mid)
          end
          edge = (lo + hi) / 2.0
        end
        [wall, edge].compact.min
      end
    rescue StandardError => e
      DabinLight.log("치수 재기 오류: #{e.class}: #{e.message}")
      [nil, nil, nil, nil]
    end

    # 붙을 수 있는 선들: 가이드선(보조선)과, 이미 넣은 조명의 가로·세로 줄. 1초에 한 번만 다시 모은다
    def snap_sources(model)
      now = Time.now.to_f
      return @src if @src && now - @src_at < 1.0
      lines = []   # [x, y, dx, dy, 종류, 기준점]
      pts = []
      sets = [model.entities]
      ae = model.active_entities
      sets << ae unless ae == model.entities
      sets.each do |ents|
        ents.grep(Sketchup::ConstructionLine).each do |c|
          next if c.hidden?
          d = c.direction
          len = Math.hypot(d.x.to_f, d.y.to_f)
          next if len < 1.0e-6      # 수직으로 선 가이드선은 제외
          p = c.position
          lines << [p.x.to_f, p.y.to_f, d.x.to_f / len, d.y.to_f / len, :guide, nil]
        end
        ents.grep(Sketchup::ConstructionPoint).each { |c| pts << [c.position.x.to_f, c.position.y.to_f] unless c.hidden? }
      end
      # 이미 넣은 조명들 (맨 바깥이든 천장 모음 그룹 안이든 모두)
      # 시스템에어컨을 넣을 때는 옆 조명을 보지 않는다 (조명 줄에 끌려가지 않게). 가이드선에는 그대로 붙는다
      unless DabinLight.kind == 'ac'
        Holes.centers(model).each do |o|
          lines << [o.x.to_f, o.y.to_f, 1.0, 0.0, :light, o] << [o.x.to_f, o.y.to_f, 0.0, 1.0, :light, o]
        end
      end
      @src_at = now
      @src = [lines, pts]
    rescue StandardError => e
      DabinLight.log("자석 준비 오류: #{e.class}: #{e.message}")
      @src = [[], []]
    end

    # 마우스 자리(pt) 가까이에 가이드선 교차점·가이드선·옆 조명 줄이 있으면 그 자리로 끌어당긴다
    def snap_to(view, pt)
      lines, pts = snap_sources(view.model)
      return nil if lines.empty? && pts.empty?
      tol = view.pixels_to_model(14, pt).to_f
      px = pt.x.to_f; py = pt.y.to_f
      lines = lines.reject { |l| l[5] && (l[5].z.to_f - pt.z.to_f).abs > 5.0 * MM }
      near = lines.map { |l| [l, ((px - l[0]) * -l[3] + (py - l[1]) * l[2]).abs] }.select { |_, d| d < tol * 1.6 }
      best = nil
      # 1) 교차점 (가이드선끼리, 가이드선과 조명 줄, 조명 줄끼리)
      near.each_with_index do |(a, _), i|
        near.each_with_index do |(b, _), j|
          next if j <= i
          next unless a[4] == :guide || b[4] == :guide   # 교차점 자석은 가이드선이 낀 곳만 (가이드선끼리, 가이드선과 조명 줄). 조명 줄끼리는 50 단위 자석이 맡는다
          den = a[2] * b[3] - a[3] * b[2]
          next if den.abs < 0.02
          t = ((b[0] - a[0]) * b[3] - (b[1] - a[1]) * b[2]) / den
          x = a[0] + a[2] * t; y = a[1] + a[3] * t
          d = Math.hypot(x - px, y - py)
          next if d > tol * 1.6
          score = d - ((a[4] == :guide && b[4] == :guide) ? tol : 0.0)   # 가이드선 교차점을 가장 먼저
          best = [score, x, y, [a, b]] if best.nil? || score < best[0]
        end
      end
      pts.each do |x, y|
        d = Math.hypot(x - px, y - py)
        best = [d - tol, x, y, []] if d < tol * 1.6 && (best.nil? || d - tol < best[0])
      end
      # 2) 선 하나 위로
      unless best
        # 가이드선이 가까이 있으면 조명 줄보다 가이드선을 먼저 잡는다
        l, d = near.select { |ll, dd| ll[4] == :guide && dd < tol }.min_by { |_, dd| dd } || near.min_by { |_, dd| dd }
        if l && d < tol
          t = (px - l[0]) * l[2] + (py - l[1]) * l[3]
          best = [d, l[0] + l[2] * t, l[1] + l[3] * t, [l]]
        end
      end
      return nil unless best
      { pt: Geom::Point3d.new(best[1], best[2], pt.z), lines: best[3], cross: best[3].size != 1 }
    rescue StandardError => e
      DabinLight.log("자석 오류: #{e.class}: #{e.message}")
      nil
    end

    # 이 자리와 가로·세로 줄이 맞는 옆 조명까지의 중심 거리. [오른쪽, 왼쪽, 뒤, 앞] (없으면 nil)
    def mates(model, pt, rc)
      lines, = snap_sources(model)
      origins = lines.select { |l| l[4] == :light }.map { |l| l[5] }.uniq
      px = pt.x.to_f; py = pt.y.to_f
      out = [nil, nil, nil, nil]
      origins.each do |o|
        next if (o.z.to_f - pt.z.to_f).abs > 5.0 * MM
        dx = o.x.to_f - px; dy = o.y.to_f - py
        i = nil
        if dy.abs < 1.0 * MM && dx.abs > 1.0 * MM
          i = dx > 0 ? 0 : 1
          d = dx.abs
        elsif dx.abs < 1.0 * MM && dy.abs > 1.0 * MM
          i = dy > 0 ? 2 : 3
          d = dy.abs
        end
        next unless i
        out[i] = d if out[i].nil? || d < out[i]
      end
      out
    rescue StandardError
      [nil, nil, nil, nil]
    end

    STEP = 50.0 unless defined?(STEP)
    FINE = 1.0 unless defined?(FINE)          # 조명 자리는 1mm 단위로 움직인다 (예전에는 50 단위)

    # 거리를 50 단위로 맞춘 자리를 돌려준다 (바꿀 게 없으면 nil)
    def step_snap(model, pt, rc, snap)
      free = [true, true]            # x축, y축으로 움직여도 되는가
      if snap
        return nil if snap[:cross]
        l = snap[:lines].first
        if l[2].abs > 0.999
          free = [true, false]       # 가로 선 위: 가로로만 움직인다
        elsif l[3].abs > 0.999
          free = [false, true]
        else
          return nil                 # 비스듬한 가이드선 위에서는 그대로 둔다
        end
      end
      mt = mates(model, pt, rc)
      x = pt.x.to_f; y = pt.y.to_f
      2.times do |ax|
        next unless free[ax]
        a = ax * 2; b = a + 1          # 그 축의 +쪽, -쪽
        ref = nil
        [a, b].each { |i| ref = [i, mt[i]] if mt[i] && (ref.nil? || mt[i] < ref[1]) }
        unless ref
          [a, b].each { |i| ref = [i, rc[i]] if rc[i] && (ref.nil? || rc[i] < ref[1]) }
        end
        next unless ref
        q = [(ref[1] / (FINE * MM)).round, 1].max * FINE * MM
        mv = (ref[1] - q) * (ref[0].even? ? 1 : -1)
        ax.zero? ? (x += mv) : (y += mv)
      end
      return nil if (x - pt.x.to_f).abs < 1.0e-6 && (y - pt.y.to_f).abs < 1.0e-6
      return nil unless ceiling_at?(model, x, y, pt.z.to_f)
      Geom::Point3d.new(x, y, pt.z)
    rescue StandardError => e
      DabinLight.log("50단위 오류: #{e.class}: #{e.message}")
      nil
    end

    # 붙은 자리 표시: 교차점은 초록 네모, 옆 조명과 줄이 맞으면 그 조명까지 점선
    def draw_snap(view, zc)
      sn = @hit[:snap]
      return unless sn
      green = Sketchup::Color.new(20, 160, 70)
      p = @hit[:pt]
      view.drawing_color = green
      sn[:lines].each do |l|
        next unless l[4] == :light
        view.line_stipple = '-'
        view.line_width = 2
        view.draw(GL_LINES, [Geom::Point3d.new(l[5].x, l[5].y, zc), Geom::Point3d.new(p.x, p.y, zc)])
      end
      view.line_stipple = ''
      view.draw_points([Geom::Point3d.new(p.x, p.y, zc)], sn[:cross] ? 12 : 9, sn[:cross] ? 1 : 3, green)
    end

    # 마우스 아래의 천장 면 (올려다보는 가로 면)
    def probe(view, x, y)
      model = view.model
      ray = view.pickray(x, y)
      # 올려다보는 화면이면 마우스가 닿은 천장, 내려다보는 화면(천장 보기를 켜지 않은 평면 화면)이면 마우스 아래의 천장
      top = ray[1].z < -0.05
      DabinLight.see_hidden = top
      return nil unless top || ray[1].z > 0.05
      r = top ? DabinLight.ceiling_from_above(model, ray[0], ray[1]) : DabinLight.ray(model, ray[0], ray[1])
      return nil unless r
      path = r[1] || []
      face = path.last
      return nil unless face.is_a?(Sketchup::Face)
      tr = Geom::Transformation.new
      path[0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
      nw = face.normal.transform(tr)
      len = nw.length.to_f
      return nil if len < 1.0e-9 || (nw.z.to_f / len).abs < 0.95
      pt = r[0]
      snap = snap_to(view, pt)
      if snap && ceiling_at?(model, snap[:pt].x, snap[:pt].y, pt.z.to_f)
        pt = snap[:pt]
      else
        snap = nil
      end
      rc = reach(model, pt)
      # 실링팬: 그 공간(천장)의 한가운데 가까이에 마우스를 대면 가운데로 끌어당긴다 (가이드선에 붙어 있을 때는 가이드선이 먼저)
      ctr = false
      if DabinLight.kind == 'fan' && snap.nil? && rc && rc.size == 4 && rc.all?
        c1 = Geom::Point3d.new(pt.x.to_f + (rc[0] - rc[1]) / 2.0, pt.y.to_f + (rc[2] - rc[3]) / 2.0, pt.z.to_f)
        tol = [view.pixels_to_model(40, pt).to_f, 150.0 * MM].max
        if pt.distance(c1).to_f <= tol && ceiling_at?(model, c1.x, c1.y, pt.z.to_f)
          r2 = reach(model, c1)
          if r2 && r2.size == 4 && r2.all?
            c2 = Geom::Point3d.new(c1.x.to_f + (r2[0] - r2[1]) / 2.0, c1.y.to_f + (r2[2] - r2[3]) / 2.0, pt.z.to_f)      # 네모가 아닌 방은 한 번 더 재서 맞춘다
            if c2.distance(c1).to_f > 1.0 * MM && ceiling_at?(model, c2.x, c2.y, pt.z.to_f)
              c1 = c2
              r2 = reach(model, c1)
            end
            if r2 && r2.all?
              pt = c1; rc = r2; ctr = true
            end
          end
        end
      end
      # 50 단위 자석: 가이드선 교차점에 붙은 게 아니면, 옆 조명 중심(없으면 가까운 천장 끝)까지의 거리를 50 단위로 맞춘다
      stepped = ctr ? nil : step_snap(model, pt, rc, snap)
      if stepped
        pt = stepped
        rc = reach(model, pt)
      end
      { pt: pt, face: face, tr: read_tr(face, tr, r[0]), path: path, reach: rc, snap: snap, center: ctr, mates: mates(model, pt, rc) }
    rescue StandardError => e
      DabinLight.log("찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    def onMouseMove(_flags, x, y, view)
      if @hold
        if (x - @hold[0]).abs < 6 && (y - @hold[1]).abs < 6
          @hit = nil
          view.invalidate
          return
        end
        @hold = nil
      end
      @hit = probe(view, x, y)
      view.tooltip = ''          # 이름은 화면에 따로 써 준다 — 풍선 도움말까지 뜨면 커서와 치수를 가린다
      view.invalidate
    end

    def ring3(rad_mm, n, z)
      cx = @hit[:pt].x.to_f; cy = @hit[:pt].y.to_f
      DabinLight.circle(rad_mm, n).map { |q| Geom::Point3d.new(cx + q[0] * MM, cy + q[1] * MM, z) }
    end

    def getExtents
      bb = Geom::BoundingBox.new
      if @hit
        zc = @hit[:pt].z.to_f
        big = if DabinLight.kind == 'fan'
                DabinLight.fan_specs[DabinLight.fan_size][:tip] + 50.0
              elsif DabinLight.kind == 'multi'
                DabinLight.multi_half.max + 60.0
              elsif DabinLight.edgelike?
                DabinLight.edge_half.max + 60.0
              elsif DabinLight.kind == 'pend'
                [DabinLight.pend_half.max, DabinLight.pend_specs[DabinLight.pend_model][:h]].max + 60.0
              elsif DabinLight.kind == 'ac'
                DabinLight.ac_specs[DabinLight.ac_model][:w] / 2.0 + 300.0
              else
                DabinLight.hole / 2.0 + DabinLight.trim + 50.0
              end
        ring3(big, 8, zc - 200.0 * MM).each { |q| bb.add(q) }
        ring3(big, 8, zc + 100.0 * MM).each { |q| bb.add(q) }
        if DabinLight.batch? && @hit[:reach] && @hit[:reach].all?
          rc = @hit[:reach]; cx = @hit[:pt].x.to_f; cy = @hit[:pt].y.to_f
          bb.add(Geom::Point3d.new(cx - rc[1], cy - rc[3], zc)); bb.add(Geom::Point3d.new(cx + rc[0], cy + rc[2], zc))
        end
      end
      bb
    end

    # 실링팬 미리보기: 천장 컵, 날개 세 장의 윤곽, 날개가 도는 원(점선)
    def draw_fan(view)
      sp = DabinLight.fan_specs[DabinLight.fan_size]
      zc = @hit[:pt].z.to_f
      cx = @hit[:pt].x.to_f; cy = @hit[:pt].y.to_f
      blue = Sketchup::Color.new(30, 90, 200)
      if @hit[:center] && @hit[:reach] && @hit[:reach].all?          # 공간 한가운데에 붙었다: 가운데를 지나는 가로·세로 줄을 초록 점선으로 보여 준다
        rc = @hit[:reach]
        view.line_stipple = '-'
        view.line_width = 2
        view.drawing_color = Sketchup::Color.new(20, 150, 70)
        view.draw(GL_LINES, [Geom::Point3d.new(cx - rc[1], cy, zc), Geom::Point3d.new(cx + rc[0], cy, zc),
                             Geom::Point3d.new(cx, cy - rc[3], zc), Geom::Point3d.new(cx, cy + rc[2], zc)])
        Sketchup.status_text = "#{DabinLight.label}: 공간 한가운데에 붙었습니다. 클릭하면 여기에 넣습니다."
      end
      view.line_stipple = ''
      view.drawing_color = Sketchup::Color.new(40, 110, 230, 70)
      view.draw(GL_POLYGON, ring3(101.0, 36, zc))
      view.line_width = 3
      view.drawing_color = blue
      view.draw(GL_LINE_LOOP, ring3(101.0, 36, zc))
      view.line_width = 2
      out = DabinLight.fan_blade_outline(sp)
      3.times do |k|
        a = (90.0 + 120.0 * k) * Math::PI / 180.0
        c = Math.cos(a); sn = Math.sin(a)
        view.draw(GL_LINE_LOOP, out.map { |u, v| Geom::Point3d.new(cx + (u * c - v * sn) * MM, cy + (u * sn + v * c) * MM, zc) })
      end
      view.line_stipple = '-'
      view.line_width = 2
      view.drawing_color = Sketchup::Color.new(240, 120, 20)
      view.draw(GL_LINE_LOOP, ring3(sp[:tip], 72, zc))
      view.line_stipple = ''
      draw_gaps(view, 101.0 * MM, zc)
      draw_snap(view, zc)
      sc = view.screen_coords(@hit[:pt])
      view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), DabinLight.label)
    end

    # 시스템에어컨 미리보기: 판넬 테두리(파란 선)와 천장 속 본체 자리(주황 점선)
    def draw_ac(view)
      sp = DabinLight.ac_specs[DabinLight.ac_model]
      hx, hy = DabinLight.ac_half
      ang = DabinLight.ac_rot * Math::PI / 180.0
      ca = Math.cos(ang); sa = Math.sin(ang)
      zc = @hit[:pt].z.to_f
      cx = @hit[:pt].x.to_f; cy = @hit[:pt].y.to_f
      # 판넬 기준(가로로 놓인 상태) 좌표를 놓인 방향대로 돌려 화면 좌표로
      at = lambda { |q| Geom::Point3d.new(cx + (q[0] * ca - q[1] * sa) * MM, cy + (q[0] * sa + q[1] * ca) * MM, zc) }
      rect = lambda { |a, b| [[-a, -b], [a, -b], [a, b], [-a, b]].map { |q| at.call(q) } }
      a = sp[:w] / 2.0; b = sp[:d] / 2.0
      view.line_stipple = ''
      view.drawing_color = Sketchup::Color.new(40, 110, 230, 70)
      view.draw(GL_POLYGON, rect.call(a, b))
      view.line_width = 3
      view.drawing_color = Sketchup::Color.new(30, 90, 200)
      view.draw(GL_LINE_LOOP, rect.call(a, b))
      # 바람 나오는 쪽(토출구): 주황 띠 + 바깥으로 나가는 화살표 세 개 + 글자
      v = sp[:d] * 0.23
      vane = [[-a + 20, -b + 12], [a - 20, -b + 12], [a - 20, -b + v], [-a + 20, -b + v]].map { |q| at.call(q) }
      orange = Sketchup::Color.new(240, 120, 20)
      view.drawing_color = Sketchup::Color.new(240, 120, 20, 170)
      view.draw(GL_POLYGON, vane)
      view.line_width = 2
      view.drawing_color = orange
      view.draw(GL_LINE_LOOP, vane)
      arrows = []
      [-0.3, 0.0, 0.3].each do |k|
        x = sp[:w] * k
        y0 = -b + v * 0.5; y1 = -b - 170.0
        arrows << at.call([x, y0]) << at.call([x, y1])
        arrows << at.call([x, y1]) << at.call([x - 45.0, y1 + 60.0])
        arrows << at.call([x, y1]) << at.call([x + 45.0, y1 + 60.0])
      end
      view.line_width = 3
      view.draw(GL_LINES, arrows)
      # 바람 빨아들이는 쪽(흡입 그릴): 가는 줄 여러 개
      g0 = -b + sp[:d] * (sp[:brand] == 'lg' ? 0.60 : 0.33)
      grille = []
      6.times do |i|
        y = g0 + 25.0 + (b - 25.0 - g0 - 25.0) * i / 5.0
        grille << at.call([-a + 40.0, y]) << at.call([a - 40.0, y])
      end
      view.line_width = 1
      view.drawing_color = Sketchup::Color.new(30, 90, 200)
      view.draw(GL_LINES, grille)
      tp = view.screen_coords(at.call([0.0, -b - 200.0]))
      begin
        view.draw_text(Geom::Point3d.new(tp.x - 30, tp.y - 8, 0), '바람 나오는 쪽', color: orange, size: 12, bold: true)
      rescue StandardError
        view.draw_text(Geom::Point3d.new(tp.x - 30, tp.y - 8, 0), '바람 나오는 쪽')
      end
      view.line_stipple = '-'
      view.line_width = 1
      view.drawing_color = Sketchup::Color.new(110, 120, 135)
      view.draw(GL_LINE_LOOP, rect.call(sp[:bw] / 2.0, sp[:bd] / 2.0))
      view.line_stipple = ''
      draw_gaps(view, [hx, hy].min * MM, zc)
      draw_snap(view, zc)
      sc = view.screen_coords(@hit[:pt])
      view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), DabinLight.label)
    end

    # 엣지등 미리보기: 프레임 테두리(파란 선)와 안쪽 확산커버(노란 면). 거실등은 판 세 장이 따로 보인다
    # 식탁등 미리보기: 천장에서 본 등 자리(파란 테두리 · 노란 불빛)와 매달린 높이 선. 긴 등은 어느 쪽이 길이 방향인지 보인다
    def draw_pend(view)
      sp = DabinLight.pend_specs[DabinLight.pend_model]
      zc = @hit[:pt].z.to_f
      cx = @hit[:pt].x.to_f; cy = @hit[:pt].y.to_f
      blue = Sketchup::Color.new(30, 90, 200)
      glow = Sketchup::Color.new(255, 205, 90, 150)
      zb = zc - sp[:h] * MM
      view.line_stipple = ''
      if sp[:r]
        view.drawing_color = glow; view.draw(GL_POLYGON, ring3(sp[:r], 48, zb))
        view.line_width = 3; view.drawing_color = blue
        view.draw(GL_LINE_LOOP, ring3(sp[:r], 48, zb))
      else
        hx, hy = DabinLight.pend_half
        box = [[-hx, -hy], [hx, -hy], [hx, hy], [-hx, hy]].map { |q| Geom::Point3d.new(cx + q[0] * MM, cy + q[1] * MM, zb) }
        view.drawing_color = glow; view.draw(GL_POLYGON, box)
        view.line_width = 3; view.drawing_color = blue; view.draw(GL_LINE_LOOP, box)
      end
      view.line_width = 1; view.line_stipple = '-'; view.drawing_color = blue
      view.draw(GL_LINES, [Geom::Point3d.new(cx, cy, zc), Geom::Point3d.new(cx, cy, zb)])
      view.line_stipple = ''
      draw_gaps(view, DabinLight.pend_half.min * MM, zc)
      draw_snap(view, zc)
      sc = view.screen_coords(@hit[:pt])
      view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), DabinLight.label)
    end

    def draw_edge(view)
      sp = DabinLight.edge_specs[DabinLight.edge_model]
      zc = @hit[:pt].z.to_f
      cx = @hit[:pt].x.to_f; cy = @hit[:pt].y.to_f
      blue = Sketchup::Color.new(30, 90, 200)
      glow = DabinLight.equip? ? Sketchup::Color.new(150, 175, 205, 150) : Sketchup::Color.new(255, 205, 90, 150)
      view.line_stipple = ''
      if sp[:r]
        view.drawing_color = glow
        view.draw(GL_POLYGON, ring3(sp[:r] - 11.0, 48, zc))
        view.line_width = 3
        view.drawing_color = blue
        view.draw(GL_LINE_LOOP, ring3(sp[:r], 48, zc))
        view.line_width = 1
        view.draw(GL_LINE_LOOP, ring3(sp[:r] - 11.0, 48, zc))
      else
        rot = DabinLight.edge_rot == 90
        at = lambda { |q| rot ? Geom::Point3d.new(cx - q[1] * MM, cy + q[0] * MM, zc) : Geom::Point3d.new(cx + q[0] * MM, cy + q[1] * MM, zc) }
        rect = lambda { |x0, x1, b| [[x0, -b], [x1, -b], [x1, b], [x0, b]].map { |q| at.call(q) } }
        n = sp[:n]; pw = sp[:pw]; step = pw + sp[:gap]; b = sp[:d] / 2.0
        n.times do |i|
          c = (i - (n - 1) / 2.0) * step
          view.drawing_color = glow
          view.draw(GL_POLYGON, rect.call(c - pw / 2.0 + 15.0, c + pw / 2.0 - 15.0, b - 15.0))
          view.line_width = 3
          view.drawing_color = blue
          view.draw(GL_LINE_LOOP, rect.call(c - pw / 2.0, c + pw / 2.0, b))
          view.line_width = 1
          view.draw(GL_LINE_LOOP, rect.call(c - pw / 2.0 + 15.0, c + pw / 2.0 - 15.0, b - 15.0))
        end
      end
      draw_gaps(view, DabinLight.edge_half.min * MM, zc)
      draw_snap(view, zc)
      sc = view.screen_coords(@hit[:pt])
      view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), DabinLight.label)
    end

    # 멀티 매입등 미리보기: 프레임(파란 선) 안에 검은 셀이 구 수만큼, 타공은 회색 점선
    def draw_multi(view)
      sp = DabinLight.multi_specs[DabinLight.multi_model]
      zc = @hit[:pt].z.to_f
      cx = @hit[:pt].x.to_f; cy = @hit[:pt].y.to_f
      rot = DabinLight.multi_rot == 90
      at = lambda { |q| rot ? Geom::Point3d.new(cx - q[1] * MM, cy + q[0] * MM, zc) : Geom::Point3d.new(cx + q[0] * MM, cy + q[1] * MM, zc) }
      rect = lambda { |x0, x1, b| [[x0, -b], [x1, -b], [x1, b], [x0, b]].map { |q| at.call(q) } }
      a = sp[:w] / 2.0; b = sp[:d] / 2.0
      view.line_stipple = ''
      view.drawing_color = Sketchup::Color.new(245, 245, 245, 200)
      view.draw(GL_POLYGON, rect.call(-a, a, b))
      step = 27.68; x0 = -(sp[:n] * step) / 2.0
      view.drawing_color = Sketchup::Color.new(25, 25, 28, 220)
      sp[:n].times { |i| view.draw(GL_POLYGON, rect.call(x0 + i * step + 1.6, x0 + (i + 1) * step - 1.6, b - 8.0)) }
      view.line_width = 3
      view.drawing_color = Sketchup::Color.new(30, 90, 200)
      view.draw(GL_LINE_LOOP, rect.call(-a, a, b))
      view.line_stipple = '-'
      view.line_width = 1
      view.drawing_color = Sketchup::Color.new(110, 120, 135)
      view.draw(GL_LINE_LOOP, rect.call(-sp[:hw] / 2.0, sp[:hw] / 2.0, sp[:hd] / 2.0))
      view.line_stipple = ''
      draw_gaps(view, DabinLight.multi_half.min * MM, zc)
      draw_snap(view, zc)
      sc = view.screen_coords(@hit[:pt])
      view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), DabinLight.label)
    end

    # ---- 묶음 배치 ----
    # 마우스가 가리키는 천장(우물 안)의 네 귀퉁이에 놓을 자리들을 계산한다. 자리는 모델 좌표 [x, y]
    # 마우스가 가이드선 두 줄의 교차점(중심 표시)에 붙어 있는가
    def centered?(hit)
      sn = hit && hit[:snap]
      sn && sn[:cross] && sn[:lines].size == 2 && sn[:lines].all? { |l| l[4] == :guide }
    end

    def batch_layout(hit)
      rc = hit[:reach]
      return { error: '천장이 끝나는 곳을 찾지 못했습니다.' } unless rc && rc.size == 4 && rc.all?
      cx = hit[:pt].x.to_f; cy = hit[:pt].y.to_f
      x0 = cx - rc[1]; x1 = cx + rc[0]; y0 = cy - rc[3]; y1 = cy + rc[2]
      multi = DabinLight.kind == 'multi'
      dir = DabinLight.batch_dir
      n = DabinLight.batch_n
      if multi
        sp = DabinLight.multi_specs[DabinLight.multi_model]
        ha = sp[:w] / 2.0; hs = sp[:d] / 2.0
      else
        ha = hs = DabinLight.spec[:flange_r]
      end
      g = [DabinLight.batch_gap, ha * 2.0 + 10.0].max * MM          # 조명끼리 겹치지 않게
      a0, a1, b0, b1 = dir == 'x' ? [x0, x1, y0, y1] : [y0, y1, x0, x1]
      ca, cb = dir == 'x' ? [cx, cy] : [cy, cx]
      if DabinLight.batch_mode == 2          # 일자: 마우스 자리(가이드선에 붙음)가 첫 조명, 거기서 한쪽으로만 늘어난다
        ld = DabinLight.line_dir
        ux, uy = [[1, 0], [0, 1], [-1, 0], [0, -1]][ld]
        pts = (0...n).map { |k| [cx + ux * k * g, cy + uy * k * g] }
        hx, hy = ld.even? ? [ha, hs] : [hs, ha]
        bad = pts.any? { |px, py| px - hx * MM < x0 - 0.5 * MM || px + hx * MM > x1 + 0.5 * MM || py - hy * MM < y0 - 0.5 * MM || py + hy * MM > y1 + 0.5 * MM }
        if bad
          return { error: "간격 #{(g * 25.4).round} 으로 #{n}개를 놓으면 천장을 벗어납니다. ↓ 키로 간격을 줄이거나 Tab 으로 방향을 돌려 주세요." }
        end
        return { pts: pts, rect: [x0, x1, y0, y1], dir: ld.even? ? 'x' : 'y', n: n, g: g, zc: hit[:pt].z.to_f, hs: hs, line: true, ld: ld }
      end
      # 묶음: 가이드선 교차점(중심 표시)에 붙었으면 그 중심 기준으로 네 귀퉁이에 대칭 (↑↓ = 벌리기·줄이기)
      if centered?(hit)
        sd = DabinLight.batch_spread * MM
        half = (n - 1) * g / 2.0
        pts = []
        [1, -1].each do |sa|
          [1, -1].each do |sb|
            n.times do |k|
              a = ca + sa * sd - half + k * g
              b = cb + sb * sd
              pts << (dir == 'x' ? [a, b] : [b, a])
            end
          end
        end
        pts = pts.uniq { |q| [(q[0] * 254.0).round, (q[1] * 254.0).round] }
        hx, hy = dir == 'x' ? [ha, hs] : [hs, ha]
        if pts.any? { |px, py| px - hx * MM < x0 - 0.5 * MM || px + hx * MM > x1 + 0.5 * MM || py - hy * MM < y0 - 0.5 * MM || py + hy * MM > y1 + 0.5 * MM }
          return { error: "중심에서 #{(sd * 25.4).round} 씩 벌리면 천장을 벗어납니다. ↓ 키로 줄여 주세요." }
        end
        if n > 1 && 2 * sd < (n - 1) * g + 2 * ha * MM
          return { error: '묶음끼리 겹칩니다. ↑ 키로 더 벌리거나 ← 키로 묶음 안 간격을 줄여 주세요.' }
        end
        return { pts: pts, rect: [x0, x1, y0, y1], dir: dir, n: n, g: g, zc: hit[:pt].z.to_f, hs: hs, center: [cx, cy], sd: sd }
      end
      ea = [ca - a0, a1 - ca].min          # 마우스 자리에서 가까운 천장 끝까지 (줄 방향)
      eb = [cb - b0, b1 - cb].min          # (옆 방향)
      if n > 1 && ea + (n - 1) * g + g / 2.0 > (a1 - a0) / 2.0
        return { error: "여기서는 #{n}개씩 놓으면 맞은편 묶음과 겹칩니다. 천장 끝 쪽으로 옮기거나 개수·간격을 줄여 주세요." }
      end
      pts = []
      [1, -1].each do |sa|
        [1, -1].each do |sb|
          n.times do |k|
            a = sa > 0 ? a0 + ea + k * g : a1 - ea - k * g
            b = sb > 0 ? b0 + eb : b1 - eb
            pts << (dir == 'x' ? [a, b] : [b, a])
          end
        end
      end
      pts = pts.uniq { |q| [(q[0] * 254.0).round, (q[1] * 254.0).round] }      # 가운데 줄에 놓으면 양쪽이 같은 자리 → 한 번만
      { pts: pts, rect: [x0, x1, y0, y1], dir: dir, n: n, ea: ea, eb: eb, g: g, zc: hit[:pt].z.to_f, hs: hs }
    end

    # 묶음 미리보기: 천장 범위(점선), 놓일 조명 전부, 한 귀퉁이의 치수(끝에서·옆에서·간격)
    def draw_batch(view)
      lay = batch_layout(@hit)
      sc = view.screen_coords(@hit[:pt])
      red = Sketchup::Color.new(215, 50, 40)
      if lay[:error]
        begin
          view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), lay[:error], color: red, size: 13, bold: true)
        rescue StandardError
          view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), lay[:error])
        end
        return
      end
      zc = lay[:zc]
      x0, x1, y0, y1 = lay[:rect]
      view.line_stipple = '-'; view.line_width = 1
      view.drawing_color = Sketchup::Color.new(110, 120, 135)
      view.draw(GL_LINE_LOOP, [[x0, y0], [x1, y0], [x1, y1], [x0, y1]].map { |q| Geom::Point3d.new(q[0], q[1], zc) })
      view.line_stipple = ''
      multi = DabinLight.kind == 'multi'
      if multi
        sp = DabinLight.multi_specs[DabinLight.multi_model]
        hx, hy = lay[:dir] == 'x' ? [sp[:w] / 2.0 * MM, sp[:d] / 2.0 * MM] : [sp[:d] / 2.0 * MM, sp[:w] / 2.0 * MM]
      else
        ring = DabinLight.circle(DabinLight.hole / 2.0, DabinLight.segs(DabinLight.hole))
        rim = DabinLight.circle(DabinLight.hole / 2.0 + DabinLight.trim, DabinLight.segs(DabinLight.hole))
      end
      lay[:pts].each do |px, py|
        if multi
          box = [[-hx, -hy], [hx, -hy], [hx, hy], [-hx, hy]].map { |q| Geom::Point3d.new(px + q[0], py + q[1], zc) }
          view.drawing_color = Sketchup::Color.new(245, 245, 245, 200); view.draw(GL_POLYGON, box)
          view.line_width = 3; view.drawing_color = Sketchup::Color.new(30, 90, 200); view.draw(GL_LINE_LOOP, box)
        else
          inner = ring.map { |q| Geom::Point3d.new(px + q[0] * MM, py + q[1] * MM, zc) }
          view.drawing_color = Sketchup::Color.new(255, 205, 90, 150); view.draw(GL_POLYGON, inner)
          view.line_width = 3; view.drawing_color = Sketchup::Color.new(30, 90, 200); view.draw(GL_LINE_LOOP, inner)
          view.line_width = 2; view.drawing_color = Sketchup::Color.new(240, 120, 20)
          view.draw(GL_LINE_LOOP, rim.map { |q| Geom::Point3d.new(px + q[0] * MM, py + q[1] * MM, zc) })
        end
      end
      dim = lambda do |a, b, dy|          # 빨간 치수선 하나 (모델 좌표 [x, y] 두 점)
        pa = Geom::Point3d.new(a[0], a[1], zc); pb = Geom::Point3d.new(b[0], b[1], zc)
        next if pa.distance(pb).to_f < 1.0 * MM
        view.line_width = 2; view.drawing_color = red
        view.draw(GL_LINES, [pa, pb])
        s2 = view.screen_coords(Geom::Point3d.linear_combination(0.5, pa, 0.5, pb))
        pos = Geom::Point3d.new(s2.x + 6, s2.y + dy, 0)
        txt = (pa.distance(pb).to_f * 25.4).round.to_s
        begin
          view.draw_text(pos, txt, color: red, size: 13, bold: true)
        rescue StandardError
          view.draw_text(pos, txt)
        end
      end
      if lay[:line]
        # 일자: 간격 · 첫 조명 뒤쪽 천장 끝까지 · 마지막 조명 앞쪽 천장 끝까지 · 첫 조명에서 양옆 천장 끝까지
        p0 = lay[:pts][0]; pl = lay[:pts][-1]
        dim.call(p0, lay[:pts][1], 8) if lay[:n] > 1
        case lay[:ld]
        when 0 then dim.call([x0, p0[1]], p0, -18); dim.call(pl, [x1, pl[1]], -18)
        when 2 then dim.call(p0, [x1, p0[1]], -18); dim.call([x0, pl[1]], pl, -18)
        when 1 then dim.call([p0[0], y0], p0, -18); dim.call(pl, [pl[0], y1], -18)
        else dim.call(p0, [p0[0], y1], -18); dim.call([pl[0], y0], pl, -18)
        end
        if lay[:ld].even?
          dim.call([p0[0], y0], p0, -18); dim.call(p0, [p0[0], y1], -18)
        else
          dim.call([x0, p0[1]], p0, -18); dim.call(p0, [x1, p0[1]], -18)
        end
        # 늘어나는 쪽 화살표
        if lay[:n] > 1
          view.line_width = 3; view.drawing_color = Sketchup::Color.new(30, 90, 200)
          view.draw(GL_LINES, [Geom::Point3d.new(p0[0], p0[1], zc), Geom::Point3d.new(pl[0], pl[1], zc)])
        end
        draw_snap(view, zc)
        arrow = %w[→ ↑ ← ↓][lay[:ld]]
        view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), "#{DabinLight.label} · 일자 #{lay[:n]}개 #{arrow} · 간격 #{(lay[:g] * 25.4).round} (↑↓ = 간격, Tab = 방향, 클릭하면 한 번에)")
        return
      end
      if lay[:center]
        # 가이드선 중심 기준: 중심에서 각 묶음까지(가로·세로) · 묶음 안 간격 · 바깥 조명에서 천장 끝까지
        cx, cy = lay[:center]
        green = Sketchup::Color.new(20, 160, 60)
        view.draw_points([Geom::Point3d.new(cx, cy, zc)], 14, 1, green)
        near = lay[:pts].min_by { |q| Math.hypot(q[0] - cx, q[1] - cy) }
        dim.call([cx, cy], [near[0], cy], -18); dim.call([cx, cy], [cx, near[1]], -18)
        far = lay[:pts].max_by { |q| q[0] }; dim.call(far, [x1, far[1]], -18)
        far = lay[:pts].max_by { |q| q[1] }; dim.call(far, [far[0], y1], -18)
        if lay[:n] > 1
          nb = lay[:pts].min_by { |q| d = Math.hypot(q[0] - near[0], q[1] - near[1]); d < 1.0 * MM ? 1.0e9 : d }
          dim.call(near, nb, 8)
        end
        view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), "#{DabinLight.label} · 가이드 중심 기준 #{lay[:pts].size}개 · 중심에서 #{(lay[:sd] * 25.4).round} (↑↓ = 벌리기·줄이기, ←→ = 묶음 안 간격 #{(lay[:g] * 25.4).round})")
        return
      end
      # 묶음: 마우스 자리(첫 조명)에서 천장 끝까지 — 하나씩 넣을 때와 같은 빨간 치수. 조명 간격도 적는다
      draw_gaps(view, lay[:hs] * MM, zc)
      draw_snap(view, zc)
      if lay[:n] > 1
        cx = @hit[:pt].x.to_f; cy = @hit[:pt].y.to_f
        nx = lay[:pts].min_by { |q| d = Math.hypot(q[0] - cx, q[1] - cy); d < 1.0 * MM ? 1.0e9 : d }     # 마우스 조명 바로 옆 조명
        dim.call([cx, cy], nx, 8)
      end
      view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), "#{DabinLight.label} · #{lay[:n]}개 × #{lay[:pts].size / lay[:n]}곳 = #{lay[:pts].size}개 · 간격 #{(lay[:g] * 25.4).round} (↑↓ = 간격, 클릭하면 한 번에)")
    end

    # 묶음·일자 배치: 방향키로 조명 간격을 벌리고 줄인다 (50 단위, Shift 를 누른 채면 10 단위). 휠은 건드리지 않는다 — 넣는 중에도 화면 확대·축소가 그대로 된다
    #   up: 늘리는 쪽이면 true / side: ← → 키 (가이드 중심에 붙어 있을 때는 묶음 안 간격)
    def nudge_gap(up, side, view)
      return false unless @hit && DabinLight.batch?
      step = @shift ? 10.0 : 50.0
      if DabinLight.batch_mode != 2 && centered?(@hit) && !side     # 가이드 중심에 붙어 있으면 ↑↓ = 벌리기·줄이기
        sp = ((DabinLight.batch_spread + (up ? step : -step)) / step).round * step
        DabinLight.set_batch_spread([sp, step].max)
        view.invalidate
        return true
      end
      ha = DabinLight.kind == 'multi' ? DabinLight.multi_specs[DabinLight.multi_model][:w] / 2.0 : DabinLight.spec[:flange_r]
      low = ((ha * 2.0 + 10.0) / step).ceil * step
      g = ((DabinLight.batch_gap + (up ? step : -step)) / step).round * step
      DabinLight.set_batch_gap([g, low].max)
      view.invalidate
      true
    end

    def onKeyUp(key, _repeat, _flags, _view)
      @shift = false if key == 16
      false
    end

    # 주어진 자리(모델 좌표)의 천장 면을 아래에서 올려다봐 찾는다
    def hit_at(model, px, py, zc)
      r = DabinLight.ray(model, Geom::Point3d.new(px, py, zc - 30.0 * MM), Geom::Vector3d.new(0, 0, 1))
      return nil unless r && (r[0].z.to_f - zc).abs < 1.0 * MM
      path = r[1] || []
      face = path.last
      return nil unless face.is_a?(Sketchup::Face)
      tr = Geom::Transformation.new
      path[0...-1].each { |e| tr *= e.transformation if e.respond_to?(:transformation) }
      { pt: Geom::Point3d.new(px, py, zc), face: face, tr: read_tr(face, tr, r[0]), path: path }
    end

    # 묶음 넣기: 계산한 자리마다 타공을 내고 조명을 넣는다 (되돌리기 한 번에 전부 취소)
    def place_batch(model, hit, shape)
      lay = batch_layout(hit)
      raise lay[:error] if lay[:error]
      zc = lay[:zc]
      old = Holes.lights(model).map { |_, o, _h| o }.select { |o| (o.z.to_f - zc).abs < 5.0 * MM }
      done = 0; skip = 0
      lay[:pts].each do |px, py|
        if old.any? { |o| Math.hypot(o.x.to_f - px, o.y.to_f - py) < 20.0 * MM }     # 이미 조명이 있는 자리
          skip += 1
          next
        end
        h = hit_at(model, px, py, zc)
        unless h
          skip += 1
          next
        end
        Holes.clear_patches(h[:face].parent.entities, h[:tr], h[:pt], shape) if shape
        Builder.cut_outline(h, Holes.outline(px, py, zc, shape)) if shape
        inst, _won = Builder.place(model, h)
        Holes.register(model, inst, h[:pt], shape) if shape
        done += 1
      end
      [done, skip]
    end

    def draw(view)
      return unless @hit
      return draw_batch(view) if DabinLight.batch?
      return draw_multi(view) if DabinLight.kind == 'multi'
      return draw_fan(view) if DabinLight.kind == 'fan'
      return draw_ac(view) if DabinLight.kind == 'ac'
      return draw_edge(view) if DabinLight.edgelike?
      return draw_pend(view) if DabinLight.kind == 'pend'
      hole = DabinLight.hole; trim = DabinLight.trim
      n = DabinLight.segs(hole)
      zc = @hit[:pt].z.to_f
      inner = ring3(hole / 2.0, n, zc)
      view.line_stipple = ''
      view.drawing_color = Sketchup::Color.new(255, 205, 90, 150)
      view.draw(GL_POLYGON, inner)
      view.line_width = 3
      view.drawing_color = Sketchup::Color.new(30, 90, 200)
      view.draw(GL_LINE_LOOP, inner)
      if trim > 0
        view.line_width = 2
        view.drawing_color = Sketchup::Color.new(240, 120, 20)
        view.draw(GL_LINE_LOOP, ring3(hole / 2.0 + trim, n, zc))
      end
      draw_gaps(view, hole / 2.0 * MM, zc)
      draw_snap(view, zc)
      sc = view.screen_coords(@hit[:pt])
      view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), DabinLight.label)
    end

    # 조명 중심에서 천장 끝까지의 치수 (조명 배치는 중심 기준으로 잰다)
    def draw_gaps(view, rad, zc)
      rc = @hit[:reach]
      return unless rc
      cx = @hit[:pt].x.to_f; cy = @hit[:pt].y.to_f
      red = Sketchup::Color.new(215, 50, 40)
      dirs = [[1, 0], [-1, 0], [0, 1], [0, -1]]
      lines = []
      labels = []
      mt = @hit[:mates] || []
      4.times do |i|
        dist = mt[i] || rc[i]          # 줄이 맞는 옆 조명이 있으면 그 조명 중심까지, 없으면 천장 끝까지
        next unless dist
        next if dist <= rad
        a = Geom::Point3d.new(cx + dirs[i][0] * rad, cy + dirs[i][1] * rad, zc)
        b = Geom::Point3d.new(cx + dirs[i][0] * dist, cy + dirs[i][1] * dist, zc)
        lines << a << b
        labels << [Geom::Point3d.linear_combination(0.5, a, 0.5, b), (dist * 25.4).round.to_s]
      end
      unless lines.empty?
        view.line_width = 2
        view.drawing_color = red
        view.draw(GL_LINES, lines)
      end
      labels.each do |pt, txt|
        sc = view.screen_coords(pt)
        pos = Geom::Point3d.new(sc.x + 6, sc.y - 18, 0)
        begin
          view.draw_text(pos, txt, color: red, size: 13, bold: true)
        rescue StandardError
          view.draw_text(pos, txt)
        end
      end
    end

    def onLButtonDown(_flags, x, y, view)
      hit = probe(view, x, y)
      unless hit
        UI.beep
        Sketchup.status_text = '천장 면(올려다본 면)에 마우스를 올린 뒤 클릭하세요.'
        return
      end
      model = view.model
      model.start_operation('조명 넣기', false)
      begin
        # 다운라이트는 둥근 타공, 시스템에어컨은 본체 크기의 네모 개구부를 낸다. 실링팬은 천장에 붙이는 것이라 안 뚫는다
        shape = case DabinLight.kind
                when 'down' then [DabinLight.hole.to_f, 0.0, 0.0, 0.0]
                when 'multi'
                  sp = DabinLight.multi_specs[DabinLight.multi_model]
                  [0.0, sp[:hw], sp[:hd], DabinLight.multi_rot * Math::PI / 180.0]
                when 'ac'
                  sp = DabinLight.ac_specs[DabinLight.ac_model]
                  [0.0, sp[:bw], sp[:bd], DabinLight.ac_rot * Math::PI / 180.0]
                end
        if DabinLight.batch?
          done, skip = place_batch(model, hit, shape)
          model.commit_operation
          @src = nil
          DabinLight.log("#{DabinLight.batch_mode == 2 ? '일자' : '묶음'} 넣기: #{DabinLight.label} | #{DabinLight.batch_n}개 간격 #{DabinLight.batch_gap.round} | 넣음 #{done} 건너뜀 #{skip}")
          Sketchup.status_text = "조명 #{done}개를 넣었습니다.#{skip > 0 ? " (#{skip}곳은 이미 조명이 있거나 천장이 아니어서 건너뜀)" : ''}"
          raise StopIteration
        end
        Holes.clear_patches(hit[:face].parent.entities, hit[:tr], hit[:pt], shape) if shape
        Builder.cut_outline(hit, Holes.outline(hit[:pt].x.to_f, hit[:pt].y.to_f, hit[:pt].z.to_f, shape)) if shape
        _inst, won = Builder.place(model, hit)
        Holes.register(model, _inst, hit[:pt], shape) if shape
        model.commit_operation
        @src = nil
        rc = (hit[:reach] || []).map { |v| v ? (v * 25.4).round : nil }
        DabinLight.log("넣기: #{DabinLight.label} | 자리 확인: #{won || '실패'} | 열린 그룹 #{(model.active_path || []).size}겹 | 자석 #{hit[:snap] ? (hit[:snap][:cross] ? '교차점' : '선') + ' ' + hit[:snap][:lines].map { |l| l[4] }.join('+') : '없음'} | 중심에서 천장 끝까지 #{rc.inspect}")
      rescue StopIteration
        nil
      rescue StandardError => e
        model.abort_operation
        DabinLight.log("넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
        UI.messagebox("조명을 넣지 못했습니다.\n#{e.message}")
      end
      @hit = nil
      view.invalidate
      view.refresh
      @@hold = [x, y]
      UI.start_timer(0.05, false) do
        begin
          model.select_tool(nil)
          model.select_tool(DabinLight::LightTool.new)
          model.active_view.invalidate
        rescue StandardError
          nil
        end
      end
    end
  end

  # 라인조명 · 마그네틱: 천장을 클릭해 시작 → 지나갈 곳을 차례로 클릭(이어진다) → Enter 로 만든다.
  #   다른 조명처럼 마우스 자리에 모양과 천장 끝까지의 치수가 뜨고, 천장은 두께와 상관없이 방 쪽 면을 잡는다 (LightTool 의 찾기를 그대로 쓴다)
  class PathTool < LightTool
    def activate
      @pts = []
      @cur = nil
      @hit = nil
      @bad = nil
      show_help
    end

    def show_help
      Sketchup.status_text = "#{DabinLight.label}: 천장을 클릭해 시작 → 지나갈 곳을 차례로 클릭 → Enter 로 만들기. (Backspace = 마지막 점 취소, Esc = 처음부터 다시)"
    end

    def half_mm
      DabinLight.kind == 'rail' ? PathLight.rail_half : DabinLight.line_w / 2.0
    end

    # 마우스 자리 → 다음 점. 앞 점에서 가로·세로에 가까우면(12도 안쪽) 똑바로 맞추고, 시작점 가까이면 시작점에 붙는다(닫기). 높이는 첫 점의 천장 높이
    def aim(view, hit)
      @bad = nil
      return nil unless hit
      p = hit[:pt]
      return p if @pts.empty?
      z0 = @pts.first.z.to_f
      if (p.z.to_f - z0).abs > 1.0 * MM
        @bad = '천장 높이가 다른 곳입니다. 같은 높이의 천장 안에서 이어 주세요.'
        return nil
      end
      a = @pts.last
      dx = p.x.to_f - a.x.to_f; dy = p.y.to_f - a.y.to_f
      ang = Math.atan2(dy.abs, dx.abs) * 180.0 / Math::PI
      if ang < 12.0 then dy = 0.0 elsif ang > 78.0 then dx = 0.0 end
      q = Geom::Point3d.new(a.x.to_f + dx, a.y.to_f + dy, z0)
      if @pts.size >= 3
        tol = view.pixels_to_model(14, @pts.first).to_f
        q = @pts.first if q.distance(@pts.first).to_f < tol
      end
      q
    end

    def onMouseMove(_flags, x, y, view)
      @hit = probe(view, x, y)
      @cur = aim(view, @hit)
      view.tooltip = ''          # 이름은 화면에 따로 써 준다 — 풍선 도움말까지 뜨면 커서와 치수를 가린다
      view.invalidate
    end

    def onLButtonDown(_flags, x, y, view)
      @hit = probe(view, x, y)
      q = aim(view, @hit)
      unless q
        UI.beep
        Sketchup.status_text = @bad || '천장 면에 마우스를 올린 뒤 클릭하세요.'
        return
      end
      return if !@pts.empty? && q.distance(@pts.last).to_f < 1.0 * MM
      @pts << q
      Sketchup.status_text = "#{DabinLight.label}: 점 #{@pts.size}개 — 이어서 클릭하거나 Enter 로 만드세요. (Backspace = 마지막 점 취소)"
      view.invalidate
    end

    def finish(view)
      return if @pts.nil? || @pts.size < 2
      pts = @pts
      @pts = []
      @cur = nil
      PathLight.run(view.model, pts)
      @src = nil
      show_help
      view.invalidate
    end

    def onReturn(view)
      finish(view)
    end

    def onKeyDown(key, _repeat, _flags, view)
      if key == 13
        finish(view)
        return true
      end
      if key == 8 && @pts && !@pts.empty?
        @pts.pop
        view.invalidate
        return true
      end
      false
    end

    def onKeyUp(_key, _repeat, _flags, _view)
      false
    end

    def onCancel(_reason, view)
      @pts = []
      @cur = nil
      show_help
      view.invalidate
    end

    def getExtents
      bb = Geom::BoundingBox.new
      (@pts || []).each { |q| bb.add(q) }
      bb.add(@cur) if @cur
      bb.add(@hit[:pt]) if @hit
      bb
    end

    def draw(view)
      pts = (@pts || []).dup
      pts << @cur if @cur && (pts.empty? || @cur.distance(pts.last).to_f > 0.5 * MM)
      h = half_mm * MM
      blue = Sketchup::Color.new(30, 90, 200)
      view.line_stipple = ''
      if pts.size >= 2
        quads = []
        (0...pts.size - 1).each do |i|
          a = pts[i]; b = pts[i + 1]
          d = b - a
          next if d.length.to_f < 0.5 * MM
          d.normalize!
          n = Geom::Vector3d.new(-d.y * h, d.x * h, 0)
          quads << a.offset(n) << b.offset(n) << b.offset(n.reverse) << a.offset(n.reverse)
        end
        unless quads.empty?
          view.drawing_color = Sketchup::Color.new(255, 205, 90, 150)
          view.draw(GL_QUADS, quads)
          view.line_width = 1
          view.drawing_color = Sketchup::Color.new(240, 120, 20)
          quads.each_slice(4) { |q4| view.draw(GL_LINE_LOOP, q4) }
        end
        view.line_width = 3
        view.drawing_color = blue
        view.draw(GL_LINE_STRIP, pts)
        (0...pts.size - 1).each do |i|
          len = pts[i].distance(pts[i + 1]).to_f
          next if len < 1.0 * MM
          sc = view.screen_coords(Geom::Point3d.linear_combination(0.5, pts[i], 0.5, pts[i + 1]))
          view.draw_text(Geom::Point3d.new(sc.x + 8, sc.y - 18, 0), (len * 25.4).round.to_s, color: blue, size: 12, bold: true) rescue view.draw_text(Geom::Point3d.new(sc.x + 8, sc.y - 18, 0), (len * 25.4).round.to_s)
        end
      elsif @cur
        sq = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map { |sx, sy| Geom::Point3d.new(@cur.x.to_f + sx * h, @cur.y.to_f + sy * h, @cur.z.to_f) }
        view.drawing_color = Sketchup::Color.new(255, 205, 90, 150)
        view.draw(GL_QUADS, sq)
        view.line_width = 3
        view.drawing_color = blue
        view.draw(GL_LINE_LOOP, sq)
      end
      view.draw_points(@pts, 8, 2, blue) if @pts && !@pts.empty?
      return unless @hit
      zc = @hit[:pt].z.to_f
      draw_gaps(view, h, zc)
      draw_snap(view, zc)
      sc = view.screen_coords(@cur || @hit[:pt])
      total = (0...[pts.size - 1, 0].max).inject(0.0) { |s, i| s + pts[i].distance(pts[i + 1]).to_f }
      msg = if @bad then @bad
            elsif (@pts || []).empty? then "#{DabinLight.label} · 클릭 = 시작"
            else "#{DabinLight.label} · 길이 #{(total * 25.4).round} · 클릭 = 이어 가기, Enter = 만들기"
            end
      view.draw_text(Geom::Point3d.new(sc.x + 44, sc.y + 40, 0), msg)
    rescue StandardError => e
      DabinLight.log("선 조명 미리보기 오류: #{e.class}: #{e.message}")
    end
  end

  # ---------------------------------------------------------------
  # 실링팬 돌리기: 넣어 둔 실링팬을 클릭하면 날개가 돌고, 다시 클릭하면 멈춘다
  # (같은 크기·색의 실링팬은 같은 컴포넌트라 함께 돈다. 되돌리기 기록은 남기지 않는다)
  # ---------------------------------------------------------------
  module Spin
    STEP = 9.0 * Math::PI / 180.0 unless defined?(STEP)   # 한 번에 도는 각도 (약 1초에 3분의 2바퀴)

    def self.list
      @list ||= []
    end

    def self.spinning?(defn)
      list.include?(defn)
    end

    def self.toggle(defn)
      if list.include?(defn)
        list.delete(defn)
      else
        list << defn
      end
      list.empty? ? stop_timer : start_timer
      list.include?(defn)
    end

    def self.stop_all
      list.clear
      stop_timer
    end

    def self.start_timer
      return if @timer
      @timer = UI.start_timer(0.04, true) { tick }
    end

    def self.stop_timer
      UI.stop_timer(@timer) if @timer
      @timer = nil
    end

    def self.tick
      rot = Geom::Transformation.rotation(ORIGIN, Z_AXIS, -STEP)
      list.delete_if { |d| !d.valid? }
      return stop_timer if list.empty?
      list.each do |d|
        d.entities.grep(Sketchup::ComponentInstance).each { |b| b.move!(rot * b.transformation) }
      end
      Sketchup.active_model.active_view.invalidate
    rescue StandardError => e
      DabinLight.log("돌리기 오류: #{e.class}: #{e.message}")
      stop_all
    end
  end

  class SpinTool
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
      Sketchup.status_text = '실링팬을 클릭하면 돌아가고, 다시 클릭하면 멈춥니다.'
    end

    def resume(_view)
      activate
    end

    def fan_at(view, x, y)
      ph = view.pick_helper
      ph.do_pick(x, y)
      ph.count.times do |i|
        (ph.path_at(i) || []).each do |e|
          next unless e.is_a?(Sketchup::ComponentInstance) && e.get_attribute(DICT, 'light') == 'fan'
          return e
        end
      end
      nil
    end

    def onMouseMove(_flags, x, y, view)
      f = fan_at(view, x, y)
      view.tooltip = f ? (Spin.spinning?(f.definition) ? '클릭: 멈추기' : '클릭: 돌리기') : ''
    end

    def onLButtonDown(_flags, x, y, view)
      f = fan_at(view, x, y)
      unless f
        UI.beep
        Sketchup.status_text = '실링팬 위에서 클릭하세요. (이 루비로 넣은 실링팬만 돌릴 수 있습니다)'
        return
      end
      on = Spin.toggle(f.definition)
      Sketchup.status_text = on ? '실링팬이 돌아갑니다. 다시 클릭하면 멈춥니다.' : '실링팬을 멈췄습니다.'
      view.invalidate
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

    # 욕실환풍기 미리보기: 실제 소스 모습 (equip_*.png)
    def self.equip_img(key)
      f = File.join(File.dirname(__FILE__), "equip_#{key}.png")
      File.exist?(f) ? 'data:image/png;base64,' + Base64.strict_encode64(File.binread(f)) : ''
    rescue StandardError
      ''
    end

    def self.html
      data = DabinLight.specs.map do |k, v|
        "'#{k}':{" + v.map { |a, b| "#{a}:#{num(b)}" }.join(',') + '}'
      end.join(',')
      fdata = DabinLight.fan_specs.map do |k, v|
        "'#{k}':{name:'#{v[:name]}',tip:#{num(v[:tip])},rise:#{num(v[:rise])},height:#{num(v[:height])},out:[" +
          DabinLight.fan_blade_outline(v).map { |a, b| "[#{a.round(1)},#{b.round(1)}]" }.join(',') + ']}'
      end.join(',')
      fcols = DabinLight.fan_colors.map { |k, v| "'#{k}':['#{v[0]}','rgb(#{v[1].join(',')})','rgb(#{v[2].join(',')})']" }.join(',')
      fbody = ([[0.0, 0.0], [88.0, 0.0], [88.0, -108.0], [80.0, -112.0], [80.0, -120.0]] + DabinLight.fan_hub_profile[1..-1]).map { |a, b| "[#{a},#{b}]" }.join(',')
      mdata = DabinLight.multi_specs.map { |k, v| "'#{k}':{name:'#{v[:name]}',short:'#{v[:short]}',w:#{num(v[:w])},d:#{num(v[:d])},n:#{v[:n]},hw:#{num(v[:hw])},hd:#{num(v[:hd])},lip:#{num(v[:lip])},up:#{num(v[:up])}}" }.join(',')
      pdata = DabinLight.pend_specs.map { |k, v| "'#{k}':{name:'#{v[:name]}',short:'#{v[:short]}',r:#{v[:r] ? num(v[:r]) : 0},w:#{v[:w] ? num(v[:w]) : 0},d:#{v[:d] ? num(v[:d]) : 0},h:#{num(v[:h])}}" }.join(',')
      qdata = DabinLight.equip_specs.map { |k, v| "'#{k}':{name:'#{v[:name]}',short:'#{v[:short]}',r:#{v[:r] ? num(v[:r]) : 0},w:#{v[:w] ? num(v[:w]) : 0},d:#{v[:d] ? num(v[:d]) : 0},h:#{num(v[:h])},n:1,pw:#{v[:w] ? num(v[:w]) : 0},gap:0,fan:#{v[:skp] ? 1 : 0},img:'#{v[:skp] ? equip_img(k) : ''}'}" }.join(',')
      edata = DabinLight.edge_light_specs.map { |k, v| "'#{k}':{name:'#{v[:name]}',short:'#{v[:short]}',r:#{v[:r] ? num(v[:r]) : 0},w:#{v[:w] ? num(v[:w]) : 0},d:#{v[:d] ? num(v[:d]) : 0},h:#{num(v[:h])},n:#{v[:n] || 1},pw:#{v[:pw] ? num(v[:pw]) : 0},gap:#{v[:gap] ? num(v[:gap]) : 0}}" }.join(',')
      adata = DabinLight.ac_specs.map { |k, v| "'#{k}':{name:'#{v[:name]}',short:'#{v[:short]}',w:#{num(v[:w])},d:#{num(v[:d])},t:#{num(v[:t])},bw:#{num(v[:bw])},bd:#{num(v[:bd])},bh:#{num(v[:bh])},brand:'#{v[:brand]}'}" }.join(',')
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none}
.head{display:flex;align-items:center;gap:10px;padding:12px 16px;background:#fff;border-bottom:1px solid #dde2ea}
.head img{width:30px;height:30px}
.head b{font-size:15px}
.head span{font-size:12px;color:#7a8494;margin-left:auto}
.wrap{display:flex;gap:14px;padding:14px 16px 0}
.form{width:262px}
.seg.wrapseg{flex-wrap:wrap}
.seg.wrapseg button{flex:1 0 46%}
.row{margin-bottom:12px}
label{display:block;font-size:12px;color:#5d6877;margin-bottom:5px;font-weight:bold}
.seg{display:flex;background:#e3e7ee;border-radius:9px;padding:3px;gap:3px}
.seg button{flex:1;border:0;background:transparent;border-radius:7px;padding:7px 0;font-size:13px;font-family:inherit;color:#4a5564;cursor:pointer;white-space:nowrap}
.seg button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.seg button:disabled{color:#a9b1bd;cursor:default}
.spec{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:4px 12px;font-size:13px}
.spec div{display:flex;justify-content:space-between;padding:6px 0;border-bottom:1px solid #eef1f5}
.spec div:last-child{border-bottom:0}
.spec span{color:#5d6877}
.spec b{color:#1f2733}
.note{font-size:12px;color:#7a8494;line-height:1.6;margin-top:10px}
.spec input{width:64px;padding:3px 5px;font-size:13px;font-family:inherit;border:1px solid #c3cad6;border-radius:6px;text-align:right}
.view{flex:1;background:#fff;border:1px solid #dde2ea;border-radius:12px;text-align:center;padding-bottom:8px}
.cap{font-size:12px;color:#7a8494;margin:9px 0 0}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:12px 16px 14px}
.foot button{min-width:92px;font-family:inherit;font-size:14px;padding:9px 0;border-radius:9px;border:1px solid #cfd5df;background:#fff;color:#3c4654;cursor:pointer}
.foot button.ok{background:#1f66d1;border-color:#1f66d1;color:#fff;font-weight:bold}
</style></head><body>
<div class="head"><img src="#{icon_data}"><b>소스넣기</b><span id="hint">천장에 마우스를 올려 미리보기 → 클릭</span></div>
<div class="wrap">
  <div class="form">
    <div class="row"><label>조명</label><div class="seg" id="kind"></div></div>
    <div class="row"><label id="lsz">크기</label><div class="seg" id="sz"></div></div>
    <div class="row"><label id="lcol">색상</label><div class="seg wrapseg" id="col"></div></div>
    <div class="row" id="rbeam"><label>배광</label><div class="seg wrapseg" id="beam"></div></div>
    <div class="row"><label>색온도</label><div class="seg wrapseg" id="tmp"></div></div>
    <div class="spec" id="spec"></div>
    <div class="row" id="brow" style="margin-top:12px"><label>배치</label><div class="seg" id="bmode"></div>
      <div class="spec" id="bopt" style="margin-top:8px">
        <div><span id="bnl">한 곳에</span><b><input id="bn" type="number" min="1" max="12" step="1"> <i id="bnu" style="font-style:normal">개 × 4곳</i></b></div>
        <div><span>조명 간격 (중심)</span><b><input id="bgap" type="number" step="10"> mm</b></div>
      </div>
    </div>
    <div class="spec" id="wrow" style="margin-top:10px;display:none"><div><span id="wlab">폭</span><b><input id="pwid" type="number" step="2"> mm</b></div></div>
    <div class="spec" id="prow" style="margin-top:10px;display:none"><div><span>모듈 간격 (중심)</span><b><input id="rgap" type="number" step="50"> mm</b></div></div>
    <div class="note" id="note">가이드선(보조선)이 만나는 곳과 옆 조명의 줄에 자석처럼 붙습니다.</div>
  </div>
  <div class="view">
    <div class="cap" id="cap1">단면 · 위가 천장 속, 아래가 방</div>
    <svg id="sec" width="300" height="170" viewBox="0 0 300 170"></svg>
    <div class="cap" id="cap2">아래에서 올려다본 모양</div>
    <svg id="plan" width="300" height="130" viewBox="0 0 300 130"></svg>
  </div>
</div>
<div class="foot"><button onclick="sketchup.cancel()">닫기</button><button class="ok" onclick="ok()">확인</button></div>
<script>
var data={#{data}},sz='#{DabinLight.size}',col='#{DabinLight.color}';
var beam='#{DabinLight.beam}',BM=#{DabinLight::BEAMS.map { |k, v| [k, v] }.to_json};
var tmp='#{DabinLight.temp}',TM=#{DabinLight::TEMPS.map { |k, v| [k, v] }.to_json},TK=#{DabinLight::TEMP_KINDS.to_json};
var adata={#{adata}},ack='#{DabinLight.ac_model}',acr='#{DabinLight.ac_rot}';
var qdata={#{qdata}},eqk='#{DabinLight.equip_model}';
var edata={#{edata}},edk='#{Sketchup.read_default(DICT, 'edge_model', 'room').to_s.then { |v| DabinLight.edge_light_specs.key?(v) ? v : 'room' }}',pdata={#{pdata}},pdk='#{DabinLight.pend_model}';
var mdata={#{mdata}},mtk='#{DabinLight.multi_model}';
var fauk='#{DabinLight.faucet_model}';
var lcol='#{DabinLight.line_color}',rcol='#{DabinLight.rail_color}',rmod='#{DabinLight.rail_mod}',rgap=#{DabinLight.rail_gap.round},rset=false,lw=#{DabinLight.line_w.round},rw=#{DabinLight.rail_w.round},wkind='';
var bat=#{[1, 2].include?(Sketchup.read_default(DICT, 'batch', 0).to_i) ? Sketchup.read_default(DICT, 'batch', 0).to_i : 0},bshown=0;
var bv={1:{n:#{[[Sketchup.read_default(DICT, 'batch_n', 3).to_i, 1].max, 6].min},gap:#{DabinLight.batch_num('batch_gap', 120.0).round}},2:{n:#{[[Sketchup.read_default(DICT, 'line_n', 4).to_i, 1].max, 12].min},gap:#{DabinLight.batch_num('line_gap', 600.0).round}}};
function bkeep(){if(bshown){var n=parseInt(el('bn').value),g=parseFloat(el('bgap').value);if(n>=1&&n<=(bshown==2?12:6))bv[bshown].n=n;if(g>=30&&g<=5000)bv[bshown].gap=g;}}
var kind='#{DabinLight.kind}',fdata={#{fdata}},fcols={#{fcols}},fbody=[#{fbody}],fsz='#{DabinLight.fan_size}',fcol='#{DabinLight.fan_color}';
function el(id){return document.getElementById(id);}
function mseg(id,items){
  var cur=rmod=='none'?[]:rmod.split(','),h='';
  items.forEach(function(it){var on=it[0]=='none'?cur.length==0:cur.indexOf(it[0])>=0;h+='<button data-k="'+it[0]+'" class="'+(on?'on':'')+'">'+it[1]+'</button>';});
  el(id).innerHTML=h;
  Array.prototype.forEach.call(el(id).children,function(b){b.onclick=function(){
    var k=b.getAttribute('data-k'),c=rmod=='none'?[]:rmod.split(',');
    if(k=='none')c=[];else{var i=c.indexOf(k);if(i>=0)c.splice(i,1);else c.push(k);}
    rmod=c.length?c.join(','):'none';load();};});
}
function seg(id,items,sel,fn){
  var h='';items.forEach(function(it){h+='<button data-k="'+it[0]+'" class="'+(it[0]==sel?'on':'')+'">'+it[1]+'</button>';});
  el(id).innerHTML=h;
  Array.prototype.forEach.call(el(id).children,function(b){b.onclick=function(){fn(b.getAttribute('data-k'));};});
}
function load(){
  if(!booted&&kind=='equip'&&qdata[eqk]&&qdata[eqk].fan)kind='vent';   // 욕실환풍기는 천장설비와 같은 방식으로 넣지만 탭은 따로 보여 준다
  if(kind=='faucet')kind='down';   // 수전은 소스넣기에서 뺐다 (소스 보관함에서 넣는다)
  seg('kind',[['down','다운라이트'],['multi','멀티 매입등'],['edge','엣지등'],['line','라인조명'],['rail','마그네틱'],['fan','실링팬'],['ac','시스템에어컨'],['vent','욕실환풍기'],['pend','식탁등'],['clock','시계 벽등'],['equip','천장설비']],kind,function(k){kind=k;if(k=='equip'||k=='vent'){var want=(k=='vent');if(!qdata[eqk]||!!qdata[eqk].fan!=want){eqk=Object.keys(qdata).filter(function(q){return !!qdata[q].fan==want;})[0];}}load();});
  el('kind').className='seg wrapseg';
  var wall=(kind=='clock'),fau=(kind=='faucet'),pth=(kind=='line'||kind=='rail');
  el('prow').style.display=(kind=='rail')?'':'none';
  el('wrow').style.display=(kind=='rail'||kind=='line')?'':'none';
  if((kind=='rail'||kind=='line')&&wkind!=kind){wkind=kind;el('pwid').value=kind=='line'?lw:rw;
    el('wlab').textContent=kind=='line'?'폭 (날개 포함, 20~150)':'레일 폭 (바깥, 16~70)';
    el('pwid').onchange=function(){var v=parseFloat(el('pwid').value);if(kind=='line'&&v>=20&&v<=150)lw=v;if(kind=='rail'&&v>=16&&v<=70)rw=v;load();};}
  var canb=(kind=='down'||kind=='multi');
  el('brow').style.display=canb?'':'none';
  if(canb){
    bkeep();
    seg('bmode',[['0','하나씩'],['1','귀퉁이 묶음'],['2','일자']],String(bat),function(k){bkeep();bat=parseInt(k);load();});
    el('bopt').style.display=bat?'':'none';
    if(bat){bshown=bat;el('bn').value=bv[bat].n;el('bgap').value=bv[bat].gap;el('bnl').textContent=bat==2?'한 줄에':'한 곳에';el('bnu').textContent=bat==2?'개':'개 × 4곳';}else{bshown=0;}
  }
  var pick=(kind=='ac'||kind=='edge'||kind=='equip'||kind=='vent'||kind=='multi'||kind=='pend'||wall||fau);
  el('lsz').textContent=kind=='rail'?'모듈':(pick?'종류':'크기');el('lcol').parentNode.style.display=pick?'none':'';
  el('rbeam').style.display=kind=='down'?'':'none';seg('beam',BM,beam,function(k){beam=k;sketchup.beam(k);load();});
  el('tmp').parentNode.style.display=TK.indexOf(kind)>=0?'':'none';seg('tmp',TM,tmp,function(k){tmp=k;sketchup.temp(k);seg('tmp',TM,tmp,arguments.callee);});
  el('lsz').parentNode.style.display=(wall||kind=='line')?'none':'';
  el('sz').className=pick?'seg wrapseg':'seg';
  el('hint').textContent=pth?'고르면 바로 시작 → 천장 클릭 → 이어서 클릭 → Enter':wall?'고르면 바로 시작 → 벽에 마우스를 올려 미리보기 → 클릭':(fau?'고르면 바로 시작 → 상판에 마우스를 올려 미리보기 → 클릭':'고르면 바로 시작 → 천장에 마우스를 올려 미리보기 → 클릭');
  el('note').textContent=wall?'벽 면에 붙습니다. 가이드선과 끝점에 맞춰 놓을 수 있습니다.':(fau?'상판 위에 놓습니다. 넣을 때 Tab을 누르면 90도씩 돕니다.':((canb&&bat==2)?'가이드선으로 첫 조명 자리를 표시해 두고 마우스를 대면 거기에 붙습니다. 그 자리에서 한쪽으로만 줄이 늘어납니다. ↑↓ = 간격, Tab = 늘어나는 방향 돌리기(→ ↑ ← ↓). 클릭 한 번에 전부 넣습니다.':(canb&&bat)?'마우스로 한 귀퉁이의 첫 조명 자리를 잡으면 나머지 귀퉁이에도 같은 치수로 놓입니다. 가이드선 두 줄로 중심을 표시하고 그 교차점에 마우스를 대면 중심에 붙어서, ↑↓ = 벌리기·줄이기, ←→ = 묶음 안 간격. Tab = 줄 방향 바꾸기.':'가이드선(보조선)이 만나는 곳과 옆 조명의 줄에 자석처럼 붙습니다.'));
  auto();
  el('cap1').textContent=wall?'앞에서 본 모양':(fau?'옆에서 본 모양 · 왼쪽이 싱크':'단면 · 위가 천장 속, 아래가 방');
  el('cap2').textContent=wall?'옆에서 본 모양 · 왼쪽이 벽':(fau?'위에서 본 모양 · 아래쪽이 싱크':'아래에서 올려다본 모양');
  if(pth){
    el('note').textContent='천장을 클릭해 시작하고, 지나갈 곳을 차례로 클릭하면 이어집니다. Enter 를 누르면 그 길을 따라 조명이 생깁니다. 꺾여도 되고(꺾이는 곳은 맞물립니다) 시작점을 다시 클릭하면 ㅁ자로 닫힙니다. Backspace = 마지막 점 취소.';
    el('cap1').textContent='단면 · 위가 천장, 아래가 방';el('cap2').textContent='아래에서 올려다본 모양';
    if(kind=='line'){seg('col',[['white','화이트'],['black','블랙']],lcol,function(k){lcol=k;load();});drawLine();}
    else{mseg('sz',[['spot','스팟'],['grill','그릴'],['bar','라인 바'],['none','레일만']]);
      seg('col',[['black','블랙'],['white','화이트']],rcol,function(k){rcol=k;load();});
      if(!rset){rset=true;el('rgap').value=rgap;}drawRail();}
  }else if(fau){
    seg('sz',[['ta253','TA253(MS) 컵세척'],['r4','R4(BS) 폭포수']],fauk,function(k){fauk=k;load();});
    drawFaucet();
  }else if(wall){
    drawClock();
  }else if(kind=='multi'){
    seg('sz',Object.keys(mdata).map(function(k){return [k,mdata[k].short];}),mtk,function(k){mtk=k;load();});
    drawMulti();
  }else if(kind=='pend'){
    seg('sz',Object.keys(pdata).map(function(k){return [k,pdata[k].short];}),pdk,function(k){pdk=k;load();});
    drawPend();
  }else if(kind=='equip'||kind=='vent'){
    seg('sz',Object.keys(qdata).filter(function(k){return !!qdata[k].fan==(kind=='vent');}).map(function(k){return [k,qdata[k].short];}),eqk,function(k){eqk=k;load();});
    drawEdge();
  }else if(kind=='edge'){
    seg('sz',Object.keys(edata).map(function(k){return [k,edata[k].short];}),edk,function(k){edk=k;load();});
    drawEdge();
  }else if(kind=='ac'){
    seg('sz',Object.keys(adata).map(function(k){return [k,adata[k].short];}),ack,function(k){ack=k;load();});
    drawAc();
  }else if(kind=='fan'){
    seg('sz',[['52','거실용 52인치'],['42','방용 42인치']],fsz,function(k){fsz=k;load();});
    seg('col',Object.keys(fcols).map(function(k){return [k,fcols[k][0]];}),fcol,function(k){fcol=k;load();});
    drawFan();
  }else{
    seg('sz',[['2','2인치'],['3','3인치'],['4','4인치'],['6','6인치']],sz,function(k){sz=k;load();});
    seg('col',[['white','화이트'],['black','블랙']],col,function(k){col=k;load();});
    draw();
  }
}
function drawLine(){
  var bk=lcol=='black',fr=bk?'#1e1e20':'#f6f6f4',ln='#4a5564',o='',p='';
  el('spec').innerHTML='<div><span>제품</span><b>매입 라인조명 '+lw+'</b></div><div><span>보이는 폭</span><b>'+lw+' mm (빛 '+Math.max(lw-16,6)+')</b></div><div><span>천장 아래로</span><b>1.2 mm</b></div><div><span>길이</span><b>그은 선 길이 그대로</b></div><div><span>프레임</span><b>'+(bk?'블랙':'화이트')+'</b></div>';
  o+='<rect width="300" height="170" fill="#fff"/><rect x="0" y="40" width="300" height="50" fill="#e8ebef"/><line x1="0" y1="90" x2="300" y2="90" stroke="#8f98a6" stroke-width="1.5"/>';
  o+='<rect x="102" y="44" width="96" height="46" fill="#f3f4f6" stroke="#b7bec9" stroke-dasharray="4 3"/>';
  o+='<rect x="90" y="90" width="24" height="5" fill="'+fr+'" stroke="'+ln+'"/><rect x="186" y="90" width="24" height="5" fill="'+fr+'" stroke="'+ln+'"/><rect x="114" y="90" width="72" height="3" fill="#fff3c9" stroke="#d9b756"/>';
  o+='<path d="M114 96 L80 160 L220 160 L186 96 Z" fill="#fff6d6" opacity=".7"/>';
  o+='<text x="150" y="30" font-size="11" fill="#5d6877" text-anchor="middle">천장 (뚫지 않고 면에 붙음)</text><text x="150" y="112" font-size="11" font-weight="bold" fill="#e0563f" text-anchor="middle">폭 '+lw+'</text>';
  el('sec').innerHTML=o;
  p+='<rect width="300" height="130" fill="#dfe3e9"/><path d="M30 34 H230 V100" fill="none" stroke="'+fr+'" stroke-width="16" stroke-linejoin="miter"/><path d="M30 34 H230 V100" fill="none" stroke="'+ln+'" stroke-width="17" stroke-linejoin="miter" opacity=".25"/><path d="M30 34 H230 V100" fill="none" stroke="'+fr+'" stroke-width="16" stroke-linejoin="miter"/><path d="M33 34 H230 V97" fill="none" stroke="#fff6d6" stroke-width="9" stroke-linejoin="miter"/>';
  p+='<text x="120" y="70" font-size="11" fill="#5d6877" text-anchor="middle">꺾이는 곳은 맞물림</text>';
  el('plan').innerHTML=p;
}
function drawRail(){
  var bk=rcol!='white',fr=bk?'#1e1e20':'#f6f6f4',ln='#4a5564',o='',p='',ks=rmod=='none'?[]:rmod.split(','),nmt={spot:'스팟 12W',grill:'그릴 12W 8구',bar:'라인 바 300'};
  var nm=ks.length?ks.map(function(k){return nmt[k];}).join(' + '):'없음 (레일만)';
  el('spec').innerHTML='<div><span>제품</span><b>마그네틱 레일 '+(rw-6)+' (48V, 매립)</b></div><div><span>천장 타공</span><b>폭 '+rw+' · 깊이 32 (홈 '+(rw-6)+', 깊이 28)</b></div><div><span>모듈</span><b>'+nm+'</b></div><div><span>여러 개 고르면</span><b>차례로 번갈아 달림</b></div><div><span>색</span><b>'+(bk?'블랙':'화이트')+'</b></div>';
  o+='<rect width="300" height="170" fill="#fff"/><rect x="0" y="0" width="300" height="84" fill="#e8ebef"/><line x1="0" y1="84" x2="300" y2="84" stroke="#8f98a6" stroke-width="1.5"/><rect x="111" y="14" width="78" height="70" fill="#fff"/>';
  o+='<path d="M111 20 H189 V84 H180 V26 H120 V84 H111 Z" fill="'+fr+'" stroke="'+ln+'"/><rect x="120" y="22" width="60" height="5" fill="#101012"/>';
  o+='<rect x="120" y="36" width="2" height="7" fill="#ba7638"/><rect x="178" y="36" width="2" height="7" fill="#ba7638"/>';
  var k0=ks[0]||'none';
  if(k0=='spot'){o+='<rect x="123" y="30" width="54" height="54" rx="4" fill="'+fr+'" stroke="#55585e"/><rect x="141" y="84" width="18" height="12" fill="'+fr+'" stroke="'+ln+'"/><rect x="118" y="96" width="64" height="66" rx="5" fill="'+fr+'" stroke="'+ln+'"/><path d="M124 162 L134 146 H166 L176 162 Z" fill="#101012"/><rect x="136" y="144" width="28" height="3" fill="#ffe9a8"/>';}
  else if(k0=='grill'){o+='<rect x="122" y="30" width="56" height="54" rx="3" fill="'+fr+'" stroke="#55585e"/><path d="M126 84 L144 60 H156 L174 84 Z" fill="#101012"/><rect x="145" y="59" width="10" height="2.5" fill="#ffe9a8"/>';}
  else if(k0=='bar'){o+='<rect x="122" y="30" width="56" height="54" rx="3" fill="'+fr+'" stroke="#55585e"/><rect x="128" y="79" width="44" height="3" fill="#fff3c9" stroke="#d9b756"/>';}
  o+='<text x="52" y="50" font-size="11" fill="#5d6877" text-anchor="middle">천장 (매립)</text><text x="236" y="50" font-size="11" font-weight="bold" fill="#e0563f" text-anchor="middle">타공 '+rw+'</text><text x="236" y="66" font-size="10" fill="#e0563f" text-anchor="middle">홈 깊이 28</text>';
  el('sec').innerHTML=o;
  p+='<rect width="300" height="130" fill="#dfe3e9"/><rect x="14" y="52" width="272" height="14" rx="2" fill="'+fr+'" stroke="'+ln+'" stroke-width=".6"/><rect x="17" y="54.5" width="266" height="9" fill="#101012"/>';
  if(ks.length){var xs=ks.length==1?[70,150,230]:[50,117,184,251];
  xs.forEach(function(x,i){var k=ks[i%ks.length];
    if(k=='spot'){p+='<circle cx="'+x+'" cy="59" r="12" fill="'+fr+'" stroke="#55585e"/><circle cx="'+x+'" cy="59" r="8" fill="#101012"/><circle cx="'+x+'" cy="59" r="5" fill="#ffe9a8"/>';}
    else if(k=='grill'){p+='<rect x="'+(x-30)+'" y="54.5" width="60" height="9" fill="'+fr+'" stroke="#55585e" stroke-width=".6"/>';for(var j=0;j<8;j++)p+='<rect x="'+(x-28.5+j*7.2)+'" y="55.7" width="6.2" height="6.6" fill="#101012"/><circle cx="'+(x-25.4+j*7.2)+'" cy="59" r="1.2" fill="#ffe9a8"/>';}
    else if(k=='bar'){p+='<rect x="'+(x-31)+'" y="54.5" width="62" height="9" rx="1.5" fill="'+fr+'" stroke="#55585e" stroke-width=".6"/><rect x="'+(x-29)+'" y="56" width="58" height="6" rx="1" fill="#fff6d6"/>';}
  });
  p+='<text x="150" y="96" font-size="11" fill="#5d6877" text-anchor="middle">'+(ks.length>1?'고른 모듈을 차례로 번갈아 · 같은 간격':'곧은 구간마다 가운데 기준 · 같은 간격')+'</text>';}
  el('plan').innerHTML=p;
}
function drawFaucet(){
  var T={ta253:{name:'DOT TA253(MS)',h:425,reach:216.1,zc:355.4,ty:0,yh:-216.1,hy:18.5,hx:16.6,z0:284.9,z1:425,sx:0,note:'컵세척기 · 3way'},
         r4:{name:'VIVANT R4(BS)',h:430,reach:235,zc:350,ty:11.5,yh:-223.5,hy:20,hx:14,z0:270,z1:430,sx:38,note:'폭포수 · 5way'}}[fauk];
  var line='#4a5564',ni='#b3b2ae',o='',k=0.36,ox=205,gy=160,red='#e0563f';
  el('spec').innerHTML='<div><span>품번</span><b>'+T.name+'</b></div><div><span>전체 높이</span><b>'+T.h+' mm</b></div><div><span>토수 거리</span><b>'+T.reach+' mm</b></div><div><span>종류</span><b>'+T.note+'</b></div><div><span>색</span><b>무광 니켈</b></div>';
  var X=function(y){return ox+y*k;},Zs=function(z){return gy-z*k;};
  o+='<rect x="0" y="0" width="300" height="170" fill="#fff"/><rect x="0" y="'+gy+'" width="300" height="10" fill="#dfe3e9"/><line x1="0" y1="'+gy+'" x2="300" y2="'+gy+'" stroke="#8f98a6" stroke-width="1.5"/>';
  o+='<path d="M'+X(T.ty)+','+Zs(60)+' L'+X(T.ty)+','+Zs(T.zc-42)+' Q'+X(T.ty)+','+Zs(T.zc)+' '+X(T.ty-42)+','+Zs(T.zc)+' L'+X(T.yh+20)+','+Zs(T.zc)+'" fill="none" stroke="'+line+'" stroke-width="'+(28*k+1.6)+'"/>';
  o+='<path d="M'+X(T.ty)+','+Zs(60)+' L'+X(T.ty)+','+Zs(T.zc-42)+' Q'+X(T.ty)+','+Zs(T.zc)+' '+X(T.ty-42)+','+Zs(T.zc)+' L'+X(T.yh+20)+','+Zs(T.zc)+'" fill="none" stroke="'+ni+'" stroke-width="'+(28*k)+'"/>';
  o+='<rect x="'+X(T.yh-T.hy)+'" y="'+Zs(T.z1)+'" width="'+(T.hy*2*k)+'" height="'+((T.z1-T.z0)*k)+'" rx="3" fill="'+ni+'" stroke="'+line+'" stroke-width="1"/>';
  if(fauk=='ta253'){
    o+='<rect x="'+X(-22.5)+'" y="'+Zs(128.5)+'" width="'+(45*k)+'" height="'+(128.5*k)+'" fill="'+ni+'" stroke="'+line+'" stroke-width="1"/><rect x="'+X(-26)+'" y="'+Zs(9.5)+'" width="'+(52*k)+'" height="'+(9.5*k)+'" fill="'+ni+'" stroke="'+line+'" stroke-width="1"/>';
    o+='<circle cx="'+X(0)+'" cy="'+Zs(68)+'" r="'+(21*k)+'" fill="'+ni+'" stroke="'+line+'" stroke-width="1"/><rect x="'+X(-5)+'" y="'+Zs(144)+'" width="'+(10*k)+'" height="'+(60*k)+'" fill="'+ni+'" stroke="'+line+'" stroke-width="0.8"/>';
  }else{
    o+='<rect x="'+X(-15.5)+'" y="'+Zs(46)+'" width="'+(61*k)+'" height="'+(46*k)+'" fill="'+ni+'" stroke="'+line+'" stroke-width="1"/><rect x="'+X(-45.5)+'" y="'+Zs(84)+'" width="'+(91*k)+'" height="'+(38*k)+'" fill="'+ni+'" stroke="'+line+'" stroke-width="1"/>';
    o+='<rect x="'+X(-45.5)-1+'" y="'+Zs(78)+'" width="2" height="'+(26*k)+'" fill="#77797c"/>';
  }
  o+='<line x1="'+X(T.yh)+'" y1="'+Zs(T.z0-8)+'" x2="'+X(T.yh)+'" y2="'+Zs(40)+'" stroke="#3b8ad8" stroke-width="1.4" stroke-dasharray="4 3"/>';
  o+='<text x="'+(X(T.yh)-6)+'" y="'+Zs(18)+'" font-size="11" font-weight="bold" fill="'+red+'" text-anchor="middle">토수 '+T.reach+'</text><text x="'+(X(T.ty)+40)+'" y="'+Zs(T.h-12)+'" font-size="11" font-weight="bold" fill="'+red+'" text-anchor="middle">높이 '+T.h+'</text>';
  el('sec').innerHTML=o;
  var p='',s=0.4,cx=150,cy=28,PX=function(x){return cx+x*s;},PY=function(y){return cy-y*s;};
  p+='<rect x="0" y="0" width="300" height="130" fill="#dfe3e9"/>';
  if(fauk=='ta253'){
    p+='<circle cx="'+PX(-78)+'" cy="'+PY(0)+'" r="'+(54*s)+'" fill="#c9ced8" stroke="'+line+'" stroke-width="1"/><circle cx="'+PX(-78)+'" cy="'+PY(0)+'" r="'+(7*s)+'" fill="#eef0f3" stroke="'+line+'" stroke-width="0.8"/>';
    p+='<rect x="'+PX(-78)+'" y="'+PY(12.5)+'" width="'+(58*s)+'" height="'+(25*s)+'" fill="'+ni+'" stroke="'+line+'" stroke-width="0.8"/>';
    p+='<rect x="'+PX(18)+'" y="'+PY(21)+'" width="'+(50*s)+'" height="'+(42*s)+'" rx="2" fill="'+ni+'" stroke="'+line+'" stroke-width="1"/>';
    p+='<circle cx="'+PX(0)+'" cy="'+PY(0)+'" r="'+(26*s)+'" fill="'+ni+'" stroke="'+line+'" stroke-width="1.2"/>';
  }else{
    p+='<rect x="'+PX(-120)+'" y="'+PY(45.5)+'" width="'+(240*s)+'" height="'+(91*s)+'" fill="'+ni+'" stroke="'+line+'" stroke-width="1.2"/>';
    p+='<rect x="'+PX(121)+'" y="'+PY(9)+'" width="'+(22*s)+'" height="'+(97*s)+'" fill="'+ni+'" stroke="'+line+'" stroke-width="1"/><rect x="'+PX(-143)+'" y="'+PY(15)+'" width="'+(23*s)+'" height="'+(14*s)+'" fill="'+ni+'" stroke="'+line+'" stroke-width="1"/>';
  }
  p+='<rect x="'+PX(T.sx-14)+'" y="'+PY(T.ty)+'" width="'+(28*s)+'" height="'+((T.ty-T.yh)*s)+'" fill="#c4c3bf" stroke="'+line+'" stroke-width="1"/>';
  p+='<rect x="'+PX(T.sx-T.hx)+'" y="'+PY(T.yh+T.hy)+'" width="'+(T.hx*2*s)+'" height="'+(T.hy*2*s)+'" rx="3" fill="'+ni+'" stroke="'+line+'" stroke-width="1.2"/>';
  p+='<text x="'+(PX(T.sx)+16)+'" y="'+(PY(T.yh)+4)+'" font-size="11" font-weight="bold" fill="#e07a14">물 나오는 쪽</text>';
  el('plan').innerHTML=p;
}
function drawClock(){
  var line='#4a5564',k=0.5,cx=150,cy=85,o='';
  el('spec').innerHTML='<div><span>제품</span><b>아이렌 LED 시계 벽등</b></div><div><span>링 지름</span><b>Φ250</b></div><div><span>전체 높이</span><b>300 mm</b></div><div><span>벽에서 나옴</span><b>48 mm</b></div><div><span>설치</span><b>벽에 부착 · 불빛 번짐 포함</b></div>';
  o+='<rect x="0" y="0" width="300" height="170" fill="#e2dcd2"/>';
  o+='<defs><radialGradient id="cg"><stop offset="0" stop-color="#ffeec8" stop-opacity="0.75"/><stop offset="0.4" stop-color="#ffeec8" stop-opacity="0.85"/><stop offset="1" stop-color="#ffeec8" stop-opacity="0"/></radialGradient></defs>';
  o+='<circle cx="'+cx+'" cy="'+cy+'" r="'+(290*k*0.58)+'" fill="url(#cg)"/>';
  o+='<rect x="'+(cx-36*k)+'" y="'+(cy-150*k)+'" width="'+(72*k)+'" height="'+(300*k)+'" rx="'+(9*k)+'" fill="#f6f6f3" stroke="'+line+'" stroke-width="1"/>';
  o+='<circle cx="'+cx+'" cy="'+cy+'" r="'+(120.5*k)+'" fill="none" stroke="#f6f6f3" stroke-width="'+(9*k)+'"/><circle cx="'+cx+'" cy="'+cy+'" r="'+(125*k)+'" fill="none" stroke="'+line+'" stroke-width="1"/><circle cx="'+cx+'" cy="'+cy+'" r="'+(116*k)+'" fill="none" stroke="#f2b13b" stroke-width="1.2"/>';
  [[305,62,4.5],[60,92,3.5]].forEach(function(h){var a=h[0]*Math.PI/180;o+='<line x1="'+(cx-Math.sin(a)*16*k)+'" y1="'+(cy+Math.cos(a)*16*k)+'" x2="'+(cx+Math.sin(a)*h[1]*k)+'" y2="'+(cy-Math.cos(a)*h[1]*k)+'" stroke="#70482e" stroke-width="'+h[2]+'" stroke-linecap="round"/>';});
  o+='<circle cx="'+cx+'" cy="'+cy+'" r="2.6" fill="#c4a260"/>';
  el('sec').innerHTML=o;
  var p='',s=0.4,wx=120,py=65;
  p+='<rect x="0" y="0" width="300" height="130" fill="#fff"/><rect x="0" y="0" width="'+wx+'" height="130" fill="#dfe3e9"/><line x1="'+wx+'" y1="0" x2="'+wx+'" y2="130" stroke="#8f98a6" stroke-width="1.5"/>';
  p+='<rect x="'+wx+'" y="'+(py-150*s)+'" width="'+(25*s)+'" height="'+(300*s)+'" fill="#f6f6f3" stroke="'+line+'" stroke-width="1"/>';
  p+='<rect x="'+(wx+25*s)+'" y="'+(py-125*s)+'" width="'+(23*s)+'" height="'+(250*s)+'" fill="#f6f6f3" stroke="'+line+'" stroke-width="1"/>';
  p+='<text x="'+(wx+48*s+12)+'" y="'+(py+4)+'" font-size="12" font-weight="bold" fill="#e0563f">벽에서 48 · 높이 300</text>';
  el('plan').innerHTML=p;
}
function drawMulti(){
  var m=mdata[mtk],o='',ox=150,cy=70,line='#4a5564',red='#e0563f',k=Math.min(250/m.w,0.9),step=27.68;
  el('spec').innerHTML='<div><span>프레임</span><b>'+m.w+' × '+m.d+'</b></div><div><span>타공</span><b>'+m.hw+' × '+m.hd+'</b></div><div><span>구 수</span><b>'+m.n+'구</b></div><div><span>색</span><b>화이트 프레임 + 블랙 내부</b></div><div><span>방향</span><b>넣을 때 Tab = 90도</b></div>';
  o+='<rect x="0" y="0" width="300" height="'+cy+'" fill="#dfe3e9"/>';
  o+='<rect x="'+(ox-m.hw/2*k)+'" y="'+(cy-m.up*k)+'" width="'+(m.hw*k)+'" height="'+(m.up*k)+'" fill="#2c2d30"/>';
  for(var i=0;i<m.n;i++){var c=ox+(i-(m.n-1)/2)*step*k;
    o+='<polygon points="'+(c-11*k)+','+cy+' '+(c+11*k)+','+cy+' '+(c+4.7*k)+','+(cy-17*k)+' '+(c-4.7*k)+','+(cy-17*k)+'" fill="#111214"/>';
    o+='<rect x="'+(c-3.7*k)+'" y="'+(cy-17*k)+'" width="'+(7.4*k)+'" height="2" fill="#ffe7a8"/>';}
  o+='<line x1="0" y1="'+cy+'" x2="300" y2="'+cy+'" stroke="#8f98a6" stroke-width="1.5"/>';
  o+='<rect x="'+(ox-m.w/2*k)+'" y="'+cy+'" width="'+(4*k+2)+'" height="3" fill="#f6f7f9" stroke="'+line+'" stroke-width="0.8"/><rect x="'+(ox+m.w/2*k-4*k-2)+'" y="'+cy+'" width="'+(4*k+2)+'" height="3" fill="#f6f7f9" stroke="'+line+'" stroke-width="0.8"/>';
  var y1=cy+24;
  o+='<line x1="'+(ox-m.w/2*k)+'" y1="'+y1+'" x2="'+(ox+m.w/2*k)+'" y2="'+y1+'" stroke="'+red+'" stroke-width="1.2"/>';
  o+='<text x="'+ox+'" y="'+(y1+15)+'" font-size="12" font-weight="bold" fill="'+red+'" text-anchor="middle">프레임 '+m.w+' · 타공 '+m.hw+'</text>';
  el('sec').innerHTML=o;
  var p='<rect x="0" y="0" width="300" height="130" fill="#dfe3e9"/>',pk=Math.min(270/m.w,1.2);
  p+='<rect x="'+(150-m.w/2*pk)+'" y="'+(65-m.d/2*pk)+'" width="'+(m.w*pk)+'" height="'+(m.d*pk)+'" rx="'+(3*pk)+'" fill="#f6f7f9" stroke="'+line+'" stroke-width="1.4"/>';
  for(var j=0;j<m.n;j++){var cc=150+(j-(m.n-1)/2)*step*pk;
    p+='<rect x="'+(cc-12.74*pk)+'" y="'+(65-21*pk)+'" width="'+(25.48*pk)+'" height="'+(42*pk)+'" fill="#1a1a1c"/>';
    p+='<circle cx="'+cc+'" cy="65" r="'+(4.2*pk)+'" fill="#ffe7a8" stroke="#96969a" stroke-width="0.8"/>';}
  el('plan').innerHTML=p;
}
function drawPend(){
  var e=pdata[pdk],round=e.r>0,W=round?e.r*2:e.w,D=round?e.r*2:e.d,line='#4a5564',o='',p='',red='#e0563f';
  el('spec').innerHTML='<div><span>제품</span><b>'+e.name+'</b></div><div><span>크기</span><b>'+(round?'Φ'+W:W+' × '+D)+'</b></div><div><span>천장에서 맨 아래까지</span><b>'+e.h+' mm</b></div><div><span>타공</span><b>없음 (천장에 매달림)</b></div>'+(round?'':'<div><span>Tab</span><b>90도 돌리기</b></div>');
  var k=Math.min(240/W,120/e.h),ox=150,top=12,bot=top+e.h*k;
  o+='<rect x="0" y="0" width="300" height="'+top+'" fill="#dfe3e9"/><line x1="0" y1="'+top+'" x2="300" y2="'+top+'" stroke="#8f98a6" stroke-width="1.5"/>';
  var wood=pdk.indexOf('vnd')==0?(pdk=='vnd_walnut'?'#6b4a33':'#c9a271'):'#f3f3f1';
  if(pdk.indexOf('vnd')==0){var bh=Math.max(75*k,6);
    o+='<line x1="'+(ox-150*k)+'" y1="'+top+'" x2="'+(ox-150*k)+'" y2="'+(bot-bh)+'" stroke="#999" stroke-width="1"/><line x1="'+(ox+150*k)+'" y1="'+top+'" x2="'+(ox+150*k)+'" y2="'+(bot-bh)+'" stroke="#999" stroke-width="1"/>';
    o+='<rect x="'+(ox-450*k)+'" y="'+(bot-bh)+'" width="'+(900*k)+'" height="'+bh+'" rx="3" fill="'+wood+'" stroke="'+line+'"/><rect x="'+(ox-440*k)+'" y="'+(bot-2)+'" width="'+(880*k)+'" height="2" fill="#fff3c9"/>';}
  else if(pdk=='melin'){var ch=Math.max(150*k,14);
    o+='<line x1="'+ox+'" y1="'+top+'" x2="'+ox+'" y2="'+(bot-ch)+'" stroke="#bbb" stroke-width="1.2"/>';
    o+='<path d="M'+(ox-12)+' '+(bot-ch)+' H'+(ox+12)+' L'+(ox+127.5*k)+' '+bot+' H'+(ox-127.5*k)+' Z" fill="#f6f6f4" stroke="'+line+'"/><rect x="'+(ox-10)+'" y="'+(bot-ch-8)+'" width="20" height="8" fill="#c9a271" stroke="'+line+'" stroke-width=".7"/>';}
  else{var rh=Math.max(100*k,8);
    o+='<line x1="'+(ox-300*k)+'" y1="'+top+'" x2="'+(ox-300*k)+'" y2="'+(bot-rh)+'" stroke="#999"/><line x1="'+(ox+300*k)+'" y1="'+top+'" x2="'+(ox+300*k)+'" y2="'+(bot-rh)+'" stroke="#999"/>';
    o+='<rect x="'+(ox-475*k)+'" y="'+(bot-rh)+'" width="'+(950*k)+'" height="'+rh+'" rx="'+(rh/2)+'" fill="#f6f6f4" stroke="'+line+'"/><rect x="'+(ox-470*k)+'" y="'+(bot-rh/2-1.5)+'" width="'+(940*k)+'" height="3" fill="#cbaa6c"/>';}
  o+='<line x1="'+(ox+W/2*k+14)+'" y1="'+top+'" x2="'+(ox+W/2*k+14)+'" y2="'+bot+'" stroke="'+red+'" stroke-width="1.2"/><text x="'+(Math.min(ox+W/2*k+18,250))+'" y="'+((top+bot)/2)+'" font-size="12" font-weight="bold" fill="'+red+'">'+e.h+'</text>';
  el('sec').innerHTML=o;
  var pk=Math.min(270/W,110/D);
  p+='<rect x="0" y="0" width="300" height="130" fill="#dfe3e9"/>';
  if(round)p+='<circle cx="150" cy="65" r="'+(e.r*pk)+'" fill="#f6f6f4" stroke="'+line+'" stroke-width="1.4"/><circle cx="150" cy="65" r="'+(e.r*pk*0.35)+'" fill="#fff6dc" stroke="#f2b13b"/>';
  else p+='<rect x="'+(150-W/2*pk)+'" y="'+(65-D/2*pk)+'" width="'+(W*pk)+'" height="'+(D*pk)+'" rx="'+(D/2*pk)+'" fill="'+wood+'" stroke="'+line+'" stroke-width="1.4"/>';
  el('plan').innerHTML=p;
}
function drawEdge(){
  var eq=(kind=='equip'||kind=='vent'),e=eq?qdata[eqk]:edata[edk],o='',ox=150,cy=70,round=e.r>0,W=round?e.r*2:e.w,D=round?e.r*2:e.d,line='#4a5564';
  el('spec').innerHTML='<div><span>크기</span><b>'+(round?'Φ'+W:W+' × '+D)+'</b></div><div><span>천장 아래로 나옴</span><b>'+e.h+' mm</b></div>'+(e.n>1?'<div><span>구성</span><b>'+e.pw+' × '+D+' 판 '+e.n+'개</b></div>':'')+'<div><span>타공</span><b>없음 (천장에 부착)</b></div>'+(round?'':'<div><span>방향</span><b>넣을 때 Tab = 90도</b></div>');
  var k=Math.min(250/W,1.6);
  o+='<rect x="0" y="0" width="300" height="'+cy+'" fill="#dfe3e9"/><line x1="0" y1="'+cy+'" x2="300" y2="'+cy+'" stroke="#8f98a6" stroke-width="1.5"/>';
  var n=e.n||1,pw=round?W:e.pw,step=pw+(e.gap||0);
  for(var i=0;i<n;i++){var c=ox+(i-(n-1)/2)*step*k,hh=Math.max(e.h*k,9);
    o+='<rect x="'+(c-pw/2*k)+'" y="'+cy+'" width="'+(pw*k)+'" height="'+hh+'" rx="4" fill="#f6f7f9" stroke="'+line+'" stroke-width="1.3"/>';
    if(!eq)o+='<rect x="'+(c-pw/2*k+13*k+2)+'" y="'+(cy+hh-3.5)+'" width="'+(pw*k-26*k-4)+'" height="3.5" fill="#ffe7a8" stroke="#f2b13b" stroke-width="0.8"/>';}
  var red='#e0563f',y1=cy+Math.max(e.h*k,9)+20;
  o+='<line x1="'+(ox-W/2*k)+'" y1="'+y1+'" x2="'+(ox+W/2*k)+'" y2="'+y1+'" stroke="'+red+'" stroke-width="1.2"/>';
  o+='<text x="'+ox+'" y="'+(y1+15)+'" font-size="12" font-weight="bold" fill="'+red+'" text-anchor="middle">'+(round?'Φ'+W:W+' × '+D)+' · 두께 '+e.h+'</text>';
  el('sec').innerHTML=o;
  var p='',pk=Math.min(270/W,112/D);
  p+='<rect x="0" y="0" width="300" height="130" fill="#dfe3e9"/>';
  if(round){
    p+='<circle cx="150" cy="65" r="'+(e.r*pk)+'" fill="#f6f7f9" stroke="'+line+'" stroke-width="1.5"/><circle cx="150" cy="65" r="'+((eq?e.r*0.62:e.r-11)*pk)+'" fill="'+(eq?'#eef0f3':'#fff6dc')+'" stroke="'+(eq?line:'#f2b13b')+'" stroke-width="1"/>';
  }else{
    for(var j=0;j<n;j++){var cc=150+(j-(n-1)/2)*step*pk;
      p+='<rect x="'+(cc-pw/2*pk)+'" y="'+(65-D/2*pk)+'" width="'+(pw*pk)+'" height="'+(D*pk)+'" rx="'+(28*pk)+'" fill="#f6f7f9" stroke="'+line+'" stroke-width="1.4"/>';
      p+='<rect x="'+(cc-pw/2*pk+15*pk)+'" y="'+(65-D/2*pk+15*pk)+'" width="'+(pw*pk-30*pk)+'" height="'+(D*pk-30*pk)+'" rx="'+(16*pk)+'" fill="#fff6dc" stroke="#f2b13b" stroke-width="1"/>';}
  }
  if(eq&&e.img){p='<rect x="0" y="0" width="300" height="130" fill="#dfe3e9"/><image href="'+e.img+'" xlink:href="'+e.img+'" x="85" y="0" width="130" height="130" preserveAspectRatio="xMidYMid meet"/>';el('cap2').textContent='실제 소스 모습';}
  el('plan').innerHTML=p;
}
function drawAc(){
  var a=adata[ack],o='',ox=150,cy=96,k=270/1480,line='#4a5564',lg=a.brand=='lg';
  el('spec').innerHTML='<div><span>판넬</span><b>'+a.w+' × '+a.d+'</b></div><div><span>천장 아래로 나옴</span><b>'+a.t+' mm</b></div><div><span>천장 속 본체</span><b>'+a.bw+' × '+a.bd+' × '+a.bh+'</b></div><div><span>타공</span><b>본체 크기 네모 개구부</b></div><div><span>방향</span><b>넣을 때 Tab = 90도씩</b></div>';
  // 단면(긴 쪽에서 본 모습): 천장, 아래로 판넬, 위로 본체
  o+='<rect x="0" y="0" width="300" height="'+cy+'" fill="#dfe3e9"/><line x1="0" y1="'+cy+'" x2="300" y2="'+cy+'" stroke="#8f98a6" stroke-width="1.5"/>';
  o+='<rect x="'+(ox-a.bw/2*k)+'" y="'+(cy-a.bh*k*1.6)+'" width="'+(a.bw*k)+'" height="'+(a.bh*k*1.6)+'" fill="#c3c8ce" stroke="#8f98a6" stroke-width="1.2"/>';
  o+='<rect x="'+(ox-a.w/2*k)+'" y="'+cy+'" width="'+(a.w*k)+'" height="'+Math.max(a.t*k*1.6,7)+'" rx="3" fill="#f6f7f9" stroke="'+line+'" stroke-width="1.3"/>';
  var red='#e0563f',y1=cy+34;
  o+='<line x1="'+(ox-a.w/2*k)+'" y1="'+y1+'" x2="'+(ox+a.w/2*k)+'" y2="'+y1+'" stroke="'+red+'" stroke-width="1.2"/>';
  o+='<text x="'+ox+'" y="'+(y1+15)+'" font-size="12" font-weight="bold" fill="'+red+'" text-anchor="middle">판넬 '+a.w+' × '+a.d+'</text>';
  el('sec').innerHTML=o;
  // 아래에서 본 모양
  var p='',pk=Math.min(270/a.w,110/a.d),hw=a.w/2*pk,hd=a.d/2*pk,px=150,py=65,R=(lg?12:20)*pk;
  var v1=-a.d/2+(lg?0.23:0.21)*a.d,g0=-a.d/2+(lg?0.60:0.33)*a.d;
  p+='<rect x="0" y="0" width="300" height="130" fill="#dfe3e9"/>';
  p+='<g>';
  p+='<rect x="'+(px-hw)+'" y="'+(py-hd)+'" width="'+(hw*2)+'" height="'+(hd*2)+'" rx="'+R+'" fill="#f6f7f9" stroke="'+line+'" stroke-width="1.4"/>';
  p+='<rect x="'+(px-hw+R)+'" y="'+(py+hd+(-a.d/2-v1)*pk+1)+'" width="'+(hw*2-R*2)+'" height="'+((v1+a.d/2)*pk-R*0.6)+'" rx="2" fill="#eceef1" stroke="'+line+'" stroke-width="0.9"/>';
  var gy=py-hd+R*0.5,gh=(a.d/2-g0)*pk-R*0.8;
  p+='<rect x="'+(px-hw+R)+'" y="'+gy+'" width="'+(hw*2-R*2)+'" height="'+gh+'" rx="'+(lg?2:R*0.8)+'" fill="'+(lg?'#e9ebee':'#f6f7f9')+'" stroke="'+line+'" stroke-width="0.9"/>';
  var n=lg?9:6,gx0=px-hw+R+(lg?4:hw*0.22),gx1=px+hw-R-(lg?4:hw*0.22);
  for(var i=1;i<n;i++){var yy=gy+(lg?3:gh*0.32)+(gh-(lg?6:gh*0.42))*i/n;p+='<line x1="'+gx0+'" y1="'+yy+'" x2="'+gx1+'" y2="'+yy+'" stroke="#9aa3b0" stroke-width="0.8"/>';}
  p+='</g>';
  el('plan').innerHTML=p;
}
function drawFan(){
  var f=fdata[fsz],bc=fcols[fcol][1],wc=fcols[fcol][2],line=fcol=='bb'?'#111':'#4a5564',o='',ox=150,cy=30;
  el('spec').innerHTML='<div><span>날개 지름</span><b>Φ'+(f.tip*2)+'</b></div><div><span>높이 (천장에서)</span><b>'+f.height+' mm</b></div><div><span>날개</span><b>3엽 · 끝이 위로 올라감</b></div><div><span>타공</span><b>없음 (천장에 부착)</b></div>';
  var k=270/(f.tip*2);
  o+='<rect x="0" y="0" width="300" height="'+cy+'" fill="#dfe3e9"/><line x1="0" y1="'+cy+'" x2="300" y2="'+cy+'" stroke="#8f98a6" stroke-width="1.5"/>';
  // 옆모습: 날개(얇은 띠) + 몸통
  var bz=139,th=Math.max(9*k,2.5),tilt=14*k,up=f.rise*k;
  o+='<polygon fill="'+wc+'" stroke="'+line+'" stroke-width="1" points="'+P([[ox-f.tip*k,cy+bz*k-up-1],[ox-f.tip*k*0.6,cy+bz*k-th/2-up*0.25],[ox-88*k,cy+bz*k-th/2-tilt/2],[ox-88*k,cy+bz*k+th/2+tilt/2],[ox-f.tip*k*0.6,cy+bz*k+th/2-up*0.2],[ox-f.tip*k,cy+bz*k-up+1]])+'"/>';
  o+='<polygon fill="'+wc+'" stroke="'+line+'" stroke-width="1" points="'+P([[ox+f.tip*k,cy+bz*k-up-1],[ox+f.tip*k*0.6,cy+bz*k-th/2-up*0.25],[ox+88*k,cy+bz*k-th/2-tilt/2],[ox+88*k,cy+bz*k+th/2+tilt/2],[ox+f.tip*k*0.6,cy+bz*k+th/2-up*0.2],[ox+f.tip*k,cy+bz*k-up+1]])+'"/>';
  var pr=fbody.map(function(q){return [ox+q[0]*k,cy-q[1]*k];}).concat(fbody.slice().reverse().map(function(q){return [ox-q[0]*k,cy-q[1]*k];}));
  o+='<polygon fill="'+bc+'" stroke="'+line+'" stroke-width="1.3" stroke-linejoin="round" points="'+P(pr)+'"/>';
  var red='#e0563f',y1=cy+f.height*k+22;
  o+='<line x1="'+(ox-f.tip*k)+'" y1="'+y1+'" x2="'+(ox+f.tip*k)+'" y2="'+y1+'" stroke="'+red+'" stroke-width="1.2"/>';
  o+='<text x="'+ox+'" y="'+(y1+15)+'" font-size="12" font-weight="bold" fill="'+red+'" text-anchor="middle">날개 지름 Φ'+(f.tip*2)+' · 높이 '+f.height+'</text>';
  el('sec').innerHTML=o;
  var p='',pk=118/(f.tip*2);
  p+='<rect x="0" y="0" width="300" height="130" fill="#dfe3e9"/>';
  p+='<circle cx="150" cy="65" r="'+(f.tip*pk)+'" fill="none" stroke="#e0761f" stroke-width="1" stroke-dasharray="4 3"/>';
  for(var i=0;i<3;i++){var a=(90+120*i)*Math.PI/180,c=Math.cos(a),sn=Math.sin(a);
    p+='<polygon fill="'+wc+'" stroke="'+line+'" stroke-width="1" stroke-linejoin="round" points="'+P(f.out.map(function(q){return [150+(q[0]*c-q[1]*sn)*pk,65-(q[0]*sn+q[1]*c)*pk];}))+'"/>';}
  p+='<circle cx="150" cy="65" r="'+(101*pk)+'" fill="'+bc+'" stroke="'+line+'" stroke-width="1.2"/>';
  el('plan').innerHTML=p;
}
function P(a){return a.map(function(q){return q[0].toFixed(1)+','+q[1].toFixed(1);}).join(' ');}
function draw(){
  var s=data[sz],ft=s.flange_t,o='',W=300,ox=150;
  var tot=Math.round((ft+s.sink_top)*10)/10;
  el('spec').innerHTML='<div><span>타공</span><b>Φ'+s.hole+'</b></div><div><span>외경 (테)</span><b>Φ'+(s.flange_r*2)+'</b></div><div><span>전체 높이</span><b>'+tot+' mm</b></div><div><span>천장 아래로 나옴</span><b>'+ft+' mm</b></div>';
  var k=Math.min(210/(s.flange_r*2),96/(s.sink_top+ft),3.4),cy=126;
  var body=col=='black'?'#2b2c30':'#f6f7f9',line=col=='black'?'#111':'#4a5564';
  function X(r){return ox+r*k;}function Y(z){return cy-z*k;}
  // 천장 (석고보드 9.5)
  o+='<rect x="0" y="'+Y(9.5)+'" width="'+W+'" height="'+(9.5*k)+'" fill="#dfe3e9"/>';
  o+='<rect x="'+X(-s.hole/2)+'" y="'+Y(9.5)+'" width="'+(s.hole*k)+'" height="'+(9.5*k)+'" fill="#fff"/>';
  var horn=[],n=16;
  for(var i=0;i<=n;i++){var t=i/n*Math.PI/2;horn.push([s.throat_r+(s.mouth_r-s.throat_r)*(1-Math.cos(t)),s.throat_z-(s.throat_z+ft)*Math.sin(t)]);}
  var prof=horn.concat([[s.flange_r-0.6,-ft],[s.flange_r,-ft+0.7],[s.flange_r,0],[s.can_r,0],[s.can_r,s.can_h],[s.top_r,s.top_z],[s.throat_r,s.top_z]]);
  [1,-1].forEach(function(sg){o+='<polygon fill="'+body+'" stroke="'+line+'" stroke-width="1.3" stroke-linejoin="round" points="'+P(prof.map(function(q){return [X(sg*q[0]),Y(q[1])];}))+'"/>';});
  o+='<polygon fill="#cdd0d5" stroke="#8f98a6" stroke-width="1.2" points="'+P([[X(-s.sink_r),Y(s.top_z)],[X(s.sink_r),Y(s.top_z)],[X(s.sink_r),Y(s.sink_top)],[X(-s.sink_r),Y(s.sink_top)]])+'"/>';
  if(beam=='spot'){      // 집중형: 유백 커버 없이 은색 반사 바닥 + 가운데 COB 칩
    o+='<rect x="'+X(-s.throat_r)+'" y="'+Y(s.throat_z+0.6)+'" width="'+(s.throat_r*2*k)+'" height="'+Math.max(1.4*k,2.5)+'" fill="#ced0d4" stroke="#8f98a6" stroke-width="1"/>';
    o+='<rect x="'+X(-s.throat_r*0.46)+'" y="'+Y(s.throat_z)+'" width="'+(s.throat_r*0.92*k)+'" height="'+Math.max(1.6*k,3)+'" fill="#ffd65c" stroke="#d6aa32" stroke-width="1"/>';
  }else{
    o+='<rect x="'+X(-s.throat_r)+'" y="'+Y(s.throat_z+0.6)+'" width="'+(s.throat_r*2*k)+'" height="'+Math.max(3*k,4)+'" fill="#ffe7a8" stroke="#f2b13b" stroke-width="1.2"/>';
  }
  o+='<text x="8" y="16" font-size="12" font-weight="bold" fill="#4a5564">'+(beam=='spot'?'집중형':'확산형')+'</text>';
  var red='#e0563f',y1=cy+18;
  o+='<line x1="'+X(-s.hole/2)+'" y1="'+y1+'" x2="'+X(s.hole/2)+'" y2="'+y1+'" stroke="'+red+'" stroke-width="1.2"/>';
  o+='<text x="'+ox+'" y="'+(y1+14)+'" font-size="12" font-weight="bold" fill="'+red+'" text-anchor="middle">타공 Φ'+s.hole+' · 외경 Φ'+(s.flange_r*2)+'</text>';
  el('sec').innerHTML=o;
  var p='',pk=Math.min(104/(s.flange_r*2),1.7);
  p+='<rect x="0" y="0" width="300" height="130" fill="#dfe3e9"/>';
  p+='<circle cx="150" cy="65" r="'+(s.flange_r*pk)+'" fill="'+body+'" stroke="'+line+'" stroke-width="1.5"/>';
  p+='<circle cx="150" cy="65" r="'+(s.mouth_r*pk)+'" fill="'+(col=='black'?'#3a3b40':'#eceef1')+'" stroke="'+line+'" stroke-width="0.8"/>';
  p+='<circle cx="150" cy="65" r="'+((s.mouth_r+s.throat_r)/2*pk)+'" fill="'+(col=='black'?'#303136':'#e3e5e9')+'" stroke="none"/>';
  if(beam=='spot'){
    p+='<circle cx="150" cy="65" r="'+(s.throat_r*pk)+'" fill="#ced0d4" stroke="#8f98a6" stroke-width="1.2"/>';
    p+='<circle cx="150" cy="65" r="'+(s.throat_r*0.46*pk)+'" fill="#ffd65c" stroke="#d6aa32" stroke-width="1.2"/>';
  }else{
    p+='<circle cx="150" cy="65" r="'+(s.throat_r*pk)+'" fill="#ffe9b0" stroke="#f2b13b" stroke-width="1.5"/>';
  }
  el('plan').innerHTML=p;
}
function ok(a){var rg=parseFloat(el('rgap').value);if(rg>=60&&rg<=5000)rgap=rg;var wv=parseFloat(el('pwid').value);if(kind=='line'&&wv>=20&&wv<=150)lw=wv;if(kind=='rail'&&wv>=16&&wv<=70)rw=wv;sketchup.path(JSON.stringify({lcol:lcol,rcol:rcol,rmod:rmod,rgap:rgap,lw:lw,rw:rw}));bkeep();sketchup.batch(JSON.stringify({on:(kind=='down'||kind=='multi')?bat:0,n1:bv[1].n,g1:bv[1].gap,n2:bv[2].n,g2:bv[2].gap}));sketchup.pend(pdk);sketchup.equip(eqk);sketchup.apply(kind=='vent'?'equip':kind,sz,col,fsz,fcol,ack,acr,edk,mtk,fauk,a===true?'auto':'ok');}
document.addEventListener('keydown',function(e){if(e.key=='Enter'){ok(false);}if(e.key=='Escape'){sketchup.cancel();}});
// 고르면 바로 넣기 도구가 켜진다 (확인을 누르지 않아도). 라인·마그네틱은 클릭 → 클릭 → Enter 로 만든다
var booted=false,autoT=null;
function auto(){if(!booted)return;clearTimeout(autoT);autoT=setTimeout(function(){ok(true);},80);}
load();
booted=true;
['bn','bgap'].forEach(function(i){el(i).onchange=auto;});
</script></body></html>
      HTML
    end

    def self.show
      if @dlg && @dlg.visible?                    # 창이 이미 떠 있으면 새로 띄우지 않고 앞으로만 가져온다
        @dlg.bring_to_front
        return
      end
      @dlg = UI::HtmlDialog.new(dialog_title: '소스넣기', preferences_key: 'DabinLightPanel8',
                                width: 700, height: 800, resizable: true,
                                style: UI::HtmlDialog::STYLE_UTILITY)
      dlg = @dlg
      dlg.add_action_callback('temp') { |_ctx, k| Sketchup.write_default(DICT, 'temp', k.to_s) if DabinLight::TEMPS.key?(k.to_s) }
      dlg.add_action_callback('beam') { |_ctx, k| Sketchup.write_default(DICT, 'beam', k.to_s) if DabinLight::BEAMS.key?(k.to_s) }
      dlg.add_action_callback('equip') do |_ctx, eqk|
        Sketchup.write_default(DICT, 'equip_model', eqk.to_s) if DabinLight.equip_specs.key?(eqk.to_s)
      end
      dlg.add_action_callback('pend') do |_ctx, pdk|
        Sketchup.write_default(DICT, 'pend_model', pdk.to_s) if DabinLight.pend_specs.key?(pdk.to_s)
      end
      dlg.add_action_callback('apply') do |_ctx, kind, sz, col, fsz, fcol, ack, acr, edk, mtk, fauk, how|
        Sketchup.write_default(DICT, 'kind', kind.to_s) if %w[down fan ac edge multi clock faucet line rail pend equip].include?(kind.to_s)
        Sketchup.write_default(DICT, 'faucet_model', fauk.to_s) if DabinLight.faucet_specs.key?(fauk.to_s)
        Sketchup.write_default(DICT, 'multi_model', mtk.to_s) if DabinLight.multi_specs.key?(mtk.to_s)
        Sketchup.write_default(DICT, 'edge_model', edk.to_s) if DabinLight.edge_light_specs.key?(edk.to_s)
        Sketchup.write_default(DICT, 'ac_model', ack.to_s) if DabinLight.ac_specs.key?(ack.to_s)
        Sketchup.write_default(DICT, 'ac_rot', [0, 90, 180, 270].include?(acr.to_s.to_i) ? acr.to_s.to_i : 0)
        Sketchup.write_default(DICT, 'size', sz.to_s) if DabinLight.specs.key?(sz.to_s)
        Sketchup.write_default(DICT, 'color', col.to_s) if %w[white black].include?(col.to_s)
        Sketchup.write_default(DICT, 'fan_size', fsz.to_s) if DabinLight.fan_specs.key?(fsz.to_s)
        Sketchup.write_default(DICT, 'fan_color', fcol.to_s) if DabinLight.fan_colors.key?(fcol.to_s)
        # 확인을 눌러도 창은 닫지 않는다 (다른 것을 넣을 때마다 다시 열지 않게). 키보드는 스케치업 쪽으로 넘겨 스페이스·Esc 가 바로 먹게 한다
        Sketchup.focus if Sketchup.respond_to?(:focus)
        if %w[line rail].include?(DabinLight.kind)          # 선을 따라가는 조명: 클릭 → 클릭 → Enter 로 만든다
          m = Sketchup.active_model
          if how.to_s != 'auto' && !m.selection.grep(Sketchup::Edge).empty?     # 선을 미리 골라 두고 확인을 누르면 예전처럼 그 선을 따라 만든다
            UI.start_timer(0.05, false) { PathLight.run(m) }
          else
            m.select_tool(PathTool.new)
          end
        else
          Sketchup.active_model.select_tool(LightTool.new)
        end
      end
      dlg.add_action_callback('path') do |_ctx, json|
        require 'json'
        v = begin
          JSON.parse(json.to_s)
        rescue StandardError
          {}
        end
        Sketchup.write_default(DICT, 'line_color', v['lcol'].to_s) if %w[white black].include?(v['lcol'].to_s)
        Sketchup.write_default(DICT, 'rail_color', v['rcol'].to_s) if %w[white black].include?(v['rcol'].to_s)
        Sketchup.write_default(DICT, 'rail_mod', v['rmod'].to_s) if v['rmod'].to_s.split(',').all? { |k| %w[spot grill bar none].include?(k) }
        Sketchup.write_default(DICT, 'rail_gap', v['rgap'].to_f) if v['rgap'].to_f >= 60.0 && v['rgap'].to_f <= 5000.0
        Sketchup.write_default(DICT, 'line_w', v['lw'].to_f) if v['lw'].to_f >= 20.0 && v['lw'].to_f <= 150.0
        Sketchup.write_default(DICT, 'rail_w', v['rw'].to_f) if v['rw'].to_f >= 16.0 && v['rw'].to_f <= 70.0
      end
      dlg.add_action_callback('batch') do |_ctx, json|
        require 'json'
        v = begin
          JSON.parse(json.to_s)
        rescue StandardError
          {}
        end
        Sketchup.write_default(DICT, 'batch', [1, 2].include?(v['on'].to_i) ? v['on'].to_i : 0)
        Sketchup.write_default(DICT, 'batch_n', v['n1'].to_i) if v['n1'].to_i >= 1 && v['n1'].to_i <= 6
        Sketchup.write_default(DICT, 'line_n', v['n2'].to_i) if v['n2'].to_i >= 1 && v['n2'].to_i <= 12
        { 'g1' => 'batch_gap', 'g2' => 'line_gap' }.each do |k, key|
          f = v[k].to_f
          Sketchup.write_default(DICT, key, f) if f >= 30.0 && f <= 5000.0
        end
      end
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

  # 천장 보기: 조명을 넣기 좋게 화면을 바로 아래에서 천장을 똑바로 올려다보는 모습으로 바꾸고, 이름이나 태그에 '바닥'·'타일'이 들어간 것을 숨긴다.
  # 한 번 더 누르면 숨긴 것을 다시 보이고 보던 화면으로 돌아간다. 모델(객체)은 돌리지 않는다
  module CeilView
    WORDS = /바닥|타일/ unless defined?(WORDS)

    def self.grp?(e)
      e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
    end

    def self.match?(e)
      [e.name.to_s, e.definition.name.to_s, (e.layer ? e.layer.name.to_s : '')].any? { |t| t =~ WORDS }
    end

    # 바로 아래에서 천장을 똑바로 올려다보는 화면으로 바꾼다 (집 전체가 화면에 꽉 차게). 원근/평행은 쓰던 그대로
    def self.look_up(view)
      c = view.camera
      @saved = { eye: c.eye, target: c.target, up: c.up, persp: c.perspective?, fov: (c.perspective? ? c.fov : nil), height: (c.perspective? ? nil : c.height) }
      bb = view.model.bounds
      ctr = bb.center
      dist = [bb.diagonal.to_f, 1000.0 * MM].max
      n = Sketchup::Camera.new(Geom::Point3d.new(ctr.x, ctr.y, bb.min.z - dist), Geom::Point3d.new(ctr.x, ctr.y, bb.max.z), Geom::Vector3d.new(0, 1, 0))
      n.perspective = c.perspective?
      if c.perspective?
        n.fov = c.fov
      else
        n.height = c.height
      end
      view.camera = n
      view.zoom_extents
    end

    # 천장 태그(이름에 '천장'이 들어간 태그)와 숨겨 둔 천장 묶음을 켜거나 끈다 → 바꾼 태그 수
    def self.ceil_show(model, on)
      n = 0
      model.layers.each do |l|
        next unless l.name.to_s.include?('천장')
        next if l.visible? == on || (!on && model.active_layer == l)
        l.visible = on
        n += 1
      end
      if on
        model.entities.each { |e| e.hidden = false if grp?(e) && e.hidden? && e.name.to_s.include?('천장') && !e.get_attribute(DICT, 'ceil_hid') }
      end
      n
    end

    # 위에서 똑바로 내려다보는 각도로 바꾼다 (평면도처럼: 화면 위쪽이 초록 축 방향, 집 전체가 화면에 꽉 차게). 원근/평행은 쓰던 그대로
    def self.look_iso(view)
      sv = @saved
      @saved = nil
      c = view.camera
      bb = view.model.bounds
      ctr = bb.center
      dist = [bb.diagonal.to_f, 1000.0 * MM].max
      eye = Geom::Point3d.new(ctr.x, ctr.y, bb.max.z + dist)
      n = Sketchup::Camera.new(eye, Geom::Point3d.new(ctr.x, ctr.y, bb.min.z), Geom::Vector3d.new(0, 1, 0))
      persp = sv ? sv[:persp] : c.perspective?
      n.perspective = persp
      if persp
        n.fov = (sv && sv[:fov]) || c.fov
      else
        n.height = (sv && sv[:height]) || c.height
      end
      view.camera = n
      view.zoom_extents
    end

    # 천장 보기 전에 보던 화면으로 돌아간다
    def self.look_back(view)
      sv = @saved
      @saved = nil
      return unless sv
      n = Sketchup::Camera.new(sv[:eye], sv[:target], sv[:up])
      n.perspective = sv[:persp]
      if sv[:persp]
        n.fov = sv[:fov]
      else
        n.height = sv[:height]
      end
      view.camera = n
    end

    def self.toggle
      model = Sketchup.active_model
      view = model.active_view
      if model.get_attribute(DICT, 'ceil_view') == true
        cnt = 0
        model.start_operation('천장 보기 끝', true)
        model.definitions.each do |d|
          d.entities.each do |e|
            next unless grp?(e) && e.get_attribute(DICT, 'ceil_hid')
            e.hidden = false
            e.delete_attribute(DICT, 'ceil_hid')
            cnt += 1
          end
        end
        model.entities.each do |e|
          next unless grp?(e) && e.get_attribute(DICT, 'ceil_hid')
          e.hidden = false
          e.delete_attribute(DICT, 'ceil_hid')
          cnt += 1
        end
        ceil_show(model, false)          # 천장은 다시 숨긴다 (천장 태그 끄기)
        model.set_attribute(DICT, 'ceil_view', false)
        model.commit_operation
        look_iso(view)
        Sketchup.status_text = "천장 보기 끝: 바닥·타일 #{cnt}개를 다시 보이게 하고, 천장을 숨기고, 위에서 내려다보는 화면으로 바꿨습니다."
        DabinLight.log("천장 보기 끝: 다시 보임 #{cnt}")
      else
        cnt = 0
        walk = nil
        walk = lambda do |ents, depth|
          ents.each do |e|
            next unless grp?(e)
            if match?(e)
              next if e.hidden?
              e.hidden = true
              e.set_attribute(DICT, 'ceil_hid', true)
              cnt += 1
            elsif depth < 3
              walk.call(e.definition.entities, depth + 1)
            end
          end
        end
        model.start_operation('천장 보기', true)
        ceil_show(model, true)           # 천장이 꺼져 있어도 켜서 보이게 한다
        walk.call(model.entities, 0)
        model.set_attribute(DICT, 'ceil_view', true)
        model.commit_operation
        look_up(view)
        Sketchup.status_text = cnt > 0 ? "천장 보기: 바닥·타일 #{cnt}개를 숨기고 화면을 뒤집었습니다. 한 번 더 누르면 돌아옵니다." : "천장 보기: 화면을 뒤집었습니다. (이름이나 태그에 '바닥'·'타일'이 들어간 것은 못 찾았습니다)"
        DabinLight.log("천장 보기: 숨김 #{cnt}")
      end
      view.invalidate
    rescue StandardError => e
      model.abort_operation if model
      DabinLight.log("천장 보기 오류: #{e.class}: #{e.message}")
      UI.messagebox("천장 보기를 하지 못했습니다.\n#{e.class}: #{e.message}")
    end
  end

  begin
    load File.join(File.dirname(__FILE__), 'switch.rb')          # 조명 켜기/끄기
  rescue StandardError, ScriptError => e
    puts "소스넣기: 조명 켜기/끄기를 읽지 못했습니다 — #{e.class}: #{e.message}"
  end

  begin
    swf = File.join(File.dirname(__FILE__), 'swlink.rb')         # 스위치: 구마다 조명을 묶어 켜고 끄기 (이 파일이 있을 때만 — 시험 중이라 아직 내보내지 않는다)
    load swf if File.exist?(swf)
  rescue StandardError, ScriptError => e
    puts "소스넣기: 스위치를 읽지 못했습니다 — #{e.class}: #{e.message}"
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    menu = UI.menu('Extensions').add_submenu('소스넣기')
    cmd = UI::Command.new('조명 넣기') { DabinLight.start }
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '조명 넣기'
    cmd.status_bar_text = '조명과 크기를 고른 뒤 천장을 클릭하면, 타공을 내고 조명을 넣습니다.'
    menu.add_item(cmd)
    menu.add_item('같은 설정으로 바로 넣기') { Sketchup.active_model.select_tool(DabinLight::LightTool.new) }
    cmd2 = UI::Command.new('실링팬 돌리기') { Sketchup.active_model.select_tool(DabinLight::SpinTool.new) }
    icon2 = File.join(File.dirname(__FILE__), 'icon_fan.png')
    if File.exist?(icon2)
      cmd2.small_icon = icon2
      cmd2.large_icon = icon2
    end
    cmd2.tooltip = '실링팬 돌리기/멈추기'
    cmd2.status_bar_text = '넣어 둔 실링팬을 클릭하면 날개가 돌아가고, 다시 클릭하면 멈춥니다.'
    menu.add_item(cmd2)
    menu.add_item('실링팬 모두 멈추기') { DabinLight::Spin.stop_all }
    tb = UI::Toolbar.new('소스넣기')
    tb.add_item(cmd)
    # 조명 켜기/끄기 (다운라이트에 빛 무늬를 얹는다) — 도구모음의 두 번째 자리
    cmds = UI::Command.new('조명 켜기/끄기') { DabinLight::Switch.toggle }
    icons = File.join(File.dirname(__FILE__), 'icon_switch.png')
    if File.exist?(icons)
      cmds.small_icon = icons
      cmds.large_icon = icons
    end
    cmds.tooltip = '조명 켜기/끄기'
    cmds.status_bar_text = '넣어 둔 다운라이트를 켜진 것처럼 보여 줍니다. 한 번 더 누르면 꺼집니다.'
    menu.add_item(cmds)
    tb.add_item(cmds)
    # 스위치: 벽의 스위치를 누르면 스위치 모양 창이 뜨고, 구마다 묶은 조명만 켜고 끈다
    if defined?(DabinLight::SwLink)
      cmdw = UI::Command.new('스위치') { DabinLight::SwLink.start }
      iconw = File.join(File.dirname(__FILE__), 'icon_swlink.png')
      if File.exist?(iconw)
        cmdw.small_icon = iconw
        cmdw.large_icon = iconw
      end
      cmdw.tooltip = '스위치'
      cmdw.status_bar_text = '벽에 넣어 둔 스위치를 누르면 스위치 창이 뜹니다. 구를 누르면 그 구에 묶은 조명만 켜지고 꺼집니다.'
      menu.add_item(cmdw)
      tb.add_item(cmdw)
    end
    tb.add_item(cmd2)
    cmd3 = UI::Command.new('천장 보기') { DabinLight::CeilView.toggle }
    icon3 = File.join(File.dirname(__FILE__), 'icon_flip.png')
    if File.exist?(icon3)
      cmd3.small_icon = icon3
      cmd3.large_icon = icon3
    end
    cmd3.tooltip = '천장 보기 (천장 켜고 바닥·타일 숨기고 뒤집기)'
    cmd3.status_bar_text = '천장을 켜고 바닥·타일을 숨긴 뒤 아래에서 올려다보게 뒤집습니다. 한 번 더 누르면 바닥이 돌아오고 천장이 숨겨지며 아이소메트릭 각도가 됩니다.'
    menu.add_item(cmd3)
    tb.add_item(cmd3)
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

  Holes.start
end

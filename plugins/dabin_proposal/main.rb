# encoding: UTF-8
# 다빈 제안서: 스케치업 화면을 자동으로 캡처해 인테리어 제안서(A4 가로, HTML → 브라우저에서 인쇄·PDF 저장)를 만든다.
#   순서: 표지 → 평면도(천장 숨김) → 아이소메트릭(천장 숨김·배경 투명) → 전체 조명 배치도 → 구역별(저장해 둔 장면 순서)
#   구역 쪽의 표는 그 장면에 "보이는 것"만 읽어서 채운다 (화면에 광선을 촘촘히 쏴서 닿는 면·물건을 모은다):
#     마감재  = 닿은 면의 재질 이름. 이름 속 낱말(타일·필름·도배…)로 종류를 나누고, 면의 방향으로 바닥·벽·천장을 나눈다
#     조명·제품 = 다빈 루비로 넣은 것 (넣을 때 종류·이름이 적혀 있다)
#     재사용  = 재질·그룹·태그 이름에 "재사용" 이 들어 있는 것
require 'sketchup.rb'
require 'json'
require 'fileutils'

module DabinProposal
  DICT = 'DabinProposal'.freeze
  MM = 1.0 / 25.4

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  # 마감재 종류: 재질 이름에 이 낱말이 들어 있으면 그 종류로 본다 (앞에 있는 것이 먼저)
  FINISH = [['재사용', '재사용'], ['타일', '타일'], ['필름', '필름'], ['도배', '도배'], ['벽지', '도배'], ['마루', '마루'], ['장판', '장판'],
            ['페인트', '페인트'], ['도장', '페인트'], ['대리석', '석재'], ['석재', '석재'], ['우드', '목재'], ['목재', '목재'], ['유리', '유리'], ['거울', '거울']].freeze

  # 다빈 루비가 물건에 적어 둔 표시 → 제안서의 구분
  KINDS = { 'DabinFurniture' => '가구', 'DabinAppliance' => '가전', 'DabinArch' => '문', 'DabinDoorFit' => '문', 'DabinJungmun' => '문',
            'DabinCurtain' => '커튼', 'DabinBaseboard' => '몰딩', 'DabinCove' => '간접등', 'DabinWell' => '천장' }.freeze

  def self.esc(s)
    s.to_s.gsub('&', '&amp;').gsub('<', '&lt;').gsub('>', '&gt;').gsub('"', '&quot;')
  end

  # 재질 이름 → [종류, 보여 줄 이름]. 종류를 모르면 [nil, 이름]
  def self.finish(name)
    n = name.to_s.strip
    kind = nil
    FINISH.each do |word, k|
      next unless n.include?(word)
      kind = k
      break
    end
    show = n.sub(/\A(재사용|타일|필름|도배|벽지|마루|장판|페인트|도장)\s*[_\-:·]\s*/, '').strip
    show = n if show.empty?
    [kind, show]
  end

  # ------------------------------------------------------------------
  # 모델 읽기 (스케치업 안에서만 돈다)
  # ------------------------------------------------------------------
  module Read
    # 물건(그룹·컴포넌트)이 다빈 루비로 넣은 것이면 [구분, 이름, 조명 종류] 를 돌려준다
    def self.product(e)
      [e, (e.respond_to?(:definition) ? e.definition : nil)].compact.each do |x|
        ds = x.attribute_dictionaries
        next unless ds
        ds.each do |d|
          nm = d.name.to_s
          next unless nm.start_with?('Dabin')
          name = e.respond_to?(:definition) ? e.definition.name.to_s : ''
          name = e.name.to_s if e.is_a?(Sketchup::Group) && !e.name.to_s.empty?
          name = e.name.to_s if name.empty? && e.respond_to?(:name)
          if nm == 'DabinLight'
            next if d['patch']
            return ['가전', name, nil] if d['light'].to_s == 'ac'
            return ['조명', name, d['light'].to_s] if d['light']
            return ['수전', name, nil] if d['item'].to_s == 'faucet'
            return ['조명', name, 'wall'] if d['wall']
          elsif KINDS[nm]
            return [KINDS[nm], name, nil]
          end
        end
      end
      nil
    rescue StandardError
      nil
    end

    # 모델 안의 모든 물건을 돈다 (숨긴 것·꺼진 태그는 건너뛴다). blk 가 :stop 을 돌려주면 그 안으로는 안 들어간다
    def self.walk(ents, tr, depth, &blk)
      ents.each do |e|
        next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        next if e.hidden? || !e.layer.visible?
        wt = tr * e.transformation
        next if blk.call(e, wt) == :stop
        walk(e.definition.entities, wt, depth + 1, &blk) if depth < 3
      end
    end

    # 모델 전체의 조명 [이름, 종류, 모델 좌표]
    def self.lights(model)
      out = []
      walk(model.entities, Geom::Transformation.new, 0) do |e, wt|
        pr = product(e)
        next unless pr
        out << [pr[1], pr[2], wt.origin, e] if pr[0] == '조명'
        :stop
      end
      out
    end

    def self.reuse_word?(s)
      s.to_s.include?('재사용')
    end

    # 지금 화면에 보이는 것을 읽는다: 화면에 광선을 격자로 쏴서 닿는 면과 물건을 모은다
    def self.visible(model, view)
      w = view.vpwidth; h = view.vpheight
      nx = 48; ny = 30
      fin = Hash.new(0); fin_rgb = {}; prod = {}; reuse = {}; total = 0
      ny.times do |j|
        nx.times do |i|
          ray = view.pickray((i + 0.5) * w / nx, (j + 0.5) * h / ny)
          hit = model.raytest(ray, true)
          next unless hit
          path = hit[1] || []
          face = path.last
          next unless face.is_a?(Sketchup::Face)
          total += 1
          tr = Geom::Transformation.new
          owner = nil
          path[0...-1].each do |e|
            tr *= e.transformation if e.respond_to?(:transformation)
            owner ||= (pr = product(e)) ? [e, pr] : nil
            if reuse_word?(e.respond_to?(:name) ? e.name : '') || (e.respond_to?(:definition) && reuse_word?(e.definition.name)) || (e.respond_to?(:layer) && reuse_word?(e.layer.name))
              nm = [e.respond_to?(:name) ? e.name.to_s : '', e.respond_to?(:definition) ? e.definition.name.to_s : '', e.respond_to?(:layer) ? e.layer.name.to_s : ''].find { |s| reuse_word?(s) }
              reuse[nm] = true
            end
          end
          reuse[face.layer.name.to_s] = true if reuse_word?(face.layer.name)
          if owner
            prod[owner[0].entityID] = owner[1]
            next
          end
          mat = face.material
          path[0...-1].reverse_each { |e| mat ||= e.material if e.respond_to?(:material) }
          next unless mat
          nw = face.normal.transform(tr)
          len = nw.length.to_f
          next if len < 1.0e-9
          z = nw.z.to_f / len
          # 광선 쪽을 보는 면이 바닥인지 천장인지: 위를 보는 면에 위에서 닿으면 바닥, 아래를 보는 면에 아래에서 닿으면 천장
          surf = if z.abs < 0.5 then '벽'
                 else ray[1].z < 0 ? '바닥' : '천장'
                 end
          key = [surf, mat.display_name.to_s]
          fin[key] += 1
          c = mat.color
          fin_rgb[key] ||= [c.red, c.green, c.blue]
        end
      end
      { fin: fin, rgb: fin_rgb, prod: prod.values, reuse: reuse.keys, total: total }
    end

    # 지금 화면에 보이는 조명 (조명은 작아서 격자로는 놓칠 수 있어 따로 센다)
    def self.lights_in_view(model, view, all)
      w = view.vpwidth; h = view.vpheight
      eye = view.camera.eye
      dir = view.camera.direction
      all.select do |_name, _kind, pos, inst|
        v = pos - eye
        next false if v.length.to_f < 1.0 || (v % dir) <= 0
        sc = view.screen_coords(pos)
        next false if sc.x < 0 || sc.x > w || sc.y < 0 || sc.y > h
        hit = model.raytest([eye, v], true)
        next true unless hit
        (hit[1] || []).include?(inst) || hit[0].distance(pos).to_f < 250.0 * MM || eye.distance(hit[0]).to_f > v.length.to_f - 50.0 * MM
      end
    end
  end

  # ------------------------------------------------------------------
  # 캡처 + 자료 모으기
  # ------------------------------------------------------------------
  module Make
    def self.out_dir(client)
      base = File.join((ENV['USERPROFILE'] || Dir.home).tr('\\', '/'), 'Documents', '다빈 제안서')
      safe = client.to_s.gsub(%r{[\\/:*?"<>|]}, ' ').strip
      safe = '제안서' if safe.empty?
      dir = File.join(base, safe)             # 같은 고객이면 같은 폴더 — 모델을 고친 뒤 다시 만들면 그 자리에 새로 덮어쓴다
      FileUtils.mkdir_p(dir)
      dir
    end

    def self.shot(view, path, w, h, clear)
      view.write_image({ filename: path, width: w, height: h, antialias: true, transparent: clear, compression: 0.9 })
    end

    # 지금 보이는 것만의 크기 (꺼진 태그·숨긴 것·도면 그림·보조선·치수는 뺀다) — 이걸 기준으로 화면에 꽉 차게 찍는다
    def self.visible_bounds(model)
      bb = Geom::BoundingBox.new
      model.entities.each do |e|
        next if e.is_a?(Sketchup::Image) || e.is_a?(Sketchup::ConstructionLine) || e.is_a?(Sketchup::ConstructionPoint) ||
                e.is_a?(Sketchup::Text) || e.is_a?(Sketchup::Dimension) || e.is_a?(Sketchup::SectionPlane)
        next unless e.respond_to?(:bounds)
        next if e.respond_to?(:hidden?) && e.hidden?
        next if e.respond_to?(:layer) && e.layer && !e.layer.visible?
        bb.add(e.bounds)
      end
      bb.empty? ? model.bounds : bb
    end

    def self.sc(v, k)
      Geom::Vector3d.new(v.x * k, v.y * k, v.z * k)
    end

    # 주어진 방향에서 본 평행 카메라: 상자(bb)가 그림(가로:세로 = asp)에 살짝 여백만 두고 꽉 차게.
    # [카메라, 그림 한가운데의 모델 좌표, 오른쪽 방향, 위쪽 방향, 그림 가로 길이, 그림 세로 길이]
    def self.fit_camera(bb, dir, up, asp)
      dir = dir.clone; dir.normalize!
      right = dir * up; right.normalize!
      upv = right * dir; upv.normalize!
      c = bb.center
      pts = (0..7).map { |i| bb.corner(i) }
      xs = pts.map { |q| (q - c) % right }; ys = pts.map { |q| (q - c) % upv }; zs = pts.map { |q| (q - c) % dir }
      w = xs.max - xs.min; h = ys.max - ys.min
      hgt = [h, w / asp].max * 1.04
      hgt = 100.0 if hgt < 1.0
      ctr = c + sc(right, (xs.max + xs.min) / 2.0) + sc(upv, (ys.max + ys.min) / 2.0)
      eye = ctr + sc(dir, zs.min - [bb.diagonal.to_f, 400.0].max)
      cam = Sketchup::Camera.new(eye, ctr, upv)
      cam.perspective = false
      cam.height = hgt
      [cam, ctr, right, upv, hgt * asp, hgt]
    end

    ASP = 1.7          # 평면도·아이소 그림의 가로:세로 (제안서 쪽의 그림 자리와 같은 비율)

    # 캡처는 한 번에 몰아서 하지 않고, 한 단계씩 띄엄띄엄(타이머) 한다.
    #   - 설정창 버튼을 누른 그 자리에서 무거운 일을 몰아서 하면 스케치업이 꺼질 수 있다
    #   - 장면을 바꾼 뒤 화면이 실제로 바뀔 틈을 줘야 캡처가 제대로 찍힌다
    #   되돌리기 묶음(작업 시작/취소)은 쓰지 않는다 — 태그·카메라·장면은 직접 기억했다가 직접 되돌린다
    def self.start(model, info, picked, &done)
      if @timer
        UI.messagebox('제안서를 만드는 중입니다. 끝날 때까지 기다려 주세요.')
        return
      end
      view = model.active_view
      dir = out_dir(info['client'])
      st = { layers: model.layers.map { |l| [l, l.visible?] }, page: model.pages.selected_page,
             tt: model.options['PageOptions']['TransitionTime'] }
      oc = view.camera
      st[:cam] = [oc.eye, oc.target, oc.up, oc.perspective?, (oc.perspective? ? oc.fov : nil), (oc.perspective? ? nil : oc.height)]
      data = { 'client' => info['client'].to_s, 'addr' => info['addr'].to_s, 'period' => info['period'].to_s,
               'date' => Time.now.strftime('%Y-%m-%d'), 'zones' => [] }
      all_lights = []
      geo = nil
      restore = lambda do
        begin
          st[:layers].each { |l, v| l.visible = v if l.valid? && l.visible? != v }
          model.options['PageOptions']['TransitionTime'] = st[:tt]
          model.pages.selected_page = st[:page] if st[:page] && st[:page].valid?
          e, t, u, per, fov, hgt = st[:cam]
          cam = Sketchup::Camera.new(e, t, u)
          cam.perspective = per
          per ? (cam.fov = fov if fov) : (cam.height = hgt if hgt)
          view.camera = cam
          view.invalidate
        rescue StandardError => er
          DabinProposal.log("되돌리기 오류: #{er.class}: #{er.message}")
        end
      end
      steps = []
      pw = 2040; ph = (pw / ASP).round
      steps << ['조명 읽기 · 천장 끄기', lambda do
        model.options['PageOptions']['TransitionTime'] = 0.0
        all_lights = Read.lights(model)
        model.layers.each { |l| l.visible = false if l.visible? && l.name.to_s.include?('천장') }     # 천장만 끈다 (조명은 그대로 보인다)
        bb = visible_bounds(model)
        cam, ctr, right, upv, gw, gh = fit_camera(bb, Geom::Vector3d.new(0, 0, -1), Geom::Vector3d.new(0, 1, 0), ASP)
        geo = [ctr, right, upv, gw, gh, bb]
        view.camera = cam
      end]
      steps << ['평면도 캡처', lambda do
        shot(view, File.join(dir, 'plan.png'), pw, ph, true)
        data['plan'] = 'plan.png'
        view.camera = fit_camera(geo[5], Geom::Vector3d.new(1, 1, -0.9), Geom::Vector3d.new(0, 0, 1), ASP)[0]
      end]
      steps << ['아이소 캡처', lambda do
        shot(view, File.join(dir, 'iso.png'), pw, ph, true)
        data['iso'] = 'iso.png'
        ctr, right, upv, gw, gh = geo
        items = all_lights.map do |name, kind, pos, _|
          v = pos - ctr
          { 'name' => name, 'kind' => kind.to_s, 'x' => ((v % right) / gw + 0.5).round(4), 'y' => (0.5 - (v % upv) / gh).round(4) }
        end
        data['lights'] = { 'items' => items, 'table' => count(all_lights.map { |n, k, _, _| [k.to_s, n] }) }
        st[:layers].each { |l, v| l.visible = v if l.valid? && l.visible? != v }      # 태그를 원래대로
      end]
      picked.each_with_index do |pk, i|
        page = model.pages.find { |q| q.name.to_s == pk['name'].to_s }
        next unless page
        steps << ["장면 '#{pk['name']}' 로 바꾸기", lambda do
          model.pages.selected_page = page
          view.camera = page.camera if page.use_camera?
        end]
        steps << ["장면 '#{pk['name']}' 캡처 · 읽기", lambda do
          file = format('zone_%02d.png', i + 1)
          shot(view, File.join(dir, file), 1600, 900, true)          # 구역 캡처도 배경은 투명
          data['zones'] << zone_data(model, view, page.name.to_s, file, pk['note'].to_s, all_lights)
        end]
      end
      steps << ['되돌리기 · 제안서 쓰기', lambda do
        restore.call
        File.open(File.join(dir, '제안서.html'), 'w:UTF-8') { |f| f.write(Html.build(data)) }
        File.open(File.join(dir, 'data.json'), 'w:UTF-8') { |f| f.write(JSON.pretty_generate(data)) }
      end]
      idx = 0
      busy = false
      DabinProposal.log("시작: #{dir} | 단계 #{steps.size} 장면 #{picked.size}")
      @timer = UI.start_timer(0.4, true) do
        next if busy
        busy = true
        begin
          if idx >= steps.size
            UI.stop_timer(@timer); @timer = nil
            DabinProposal.log("끝: 구역 #{data['zones'].size} 조명 #{(data['lights'] || {})['items'].to_a.size}")
            done.call(dir, nil)
          else
            name, fn = steps[idx]
            DabinProposal.log("단계 #{idx + 1}/#{steps.size}: #{name}")
            Sketchup.status_text = "제안서: #{name} (#{idx + 1}/#{steps.size})"
            fn.call
            idx += 1
          end
        rescue StandardError => e
          UI.stop_timer(@timer) if @timer
          @timer = nil
          DabinProposal.log("오류(#{steps[idx] ? steps[idx][0] : '끝'}): #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
          restore.call
          done.call(nil, "#{e.class}: #{e.message}")
        ensure
          busy = false
        end
      end
    end

    # 한 구역(장면)의 표 내용: 지금 화면에 보이는 것을 읽어서 만든다
    def self.zone_data(model, view, name, file, note, all_lights)
      vis = Read.visible(model, view)
      lv = Read.lights_in_view(model, view, all_lights)
      min = [(vis[:total] * 0.004).ceil, 2].max
      fins = []; reuse = vis[:reuse].map { |n| ['', clean_reuse(n)] }
      vis[:fin].sort_by { |_, n| -n }.each do |(surf, mname), n|
        next if n < min
        next if mname.start_with?('다빈') || mname =~ /\A(IB60_|R4_|TA253)/        # 루비가 만든 재질은 제품 쪽에서 다룬다
        kind, show = DabinProposal.finish(mname)
        if kind == '재사용'
          reuse << [surf, show]
        elsif kind
          fins << { 'surf' => surf, 'kind' => kind, 'name' => show, 'rgb' => vis[:rgb][[surf, mname]] }
        elsif n >= vis[:total] * 0.03 && mname !~ /\A(Material|재질|Color|색상|<)/i
          fins << { 'surf' => surf, 'kind' => '', 'name' => mname, 'rgb' => vis[:rgb][[surf, mname]] }
        end
      end
      prods = vis[:prod].reject { |c, _, _| c == '조명' }
      prods.each { |c, n, _| reuse << [c, clean_reuse(n)] if Read.reuse_word?(n) }
      { 'name' => name, 'img' => file, 'note' => note, 'fins' => fins,
        'lights' => count(lv.map { |n, k, _, _| [k.to_s, n] }),
        'prods' => count(prods.reject { |_, n, _| Read.reuse_word?(n) }.map { |c, n, _| [c, n] }),
        'reuse' => reuse.uniq }
    end

    def self.clean_reuse(n)
      s = n.to_s.gsub('재사용', '').gsub(/[_\-()\[\]]+/, ' ').strip
      s.empty? ? n.to_s : s
    end

    # [[구분, 이름], …] → [[구분, 이름, 개수], …]
    def self.count(list)
      h = Hash.new(0)
      list.each { |k| h[k] += 1 }
      h.map { |(a, b), n| [a, b, n] }.sort_by { |a, b, _| [a.to_s, b.to_s] }
    end
  end

  # ------------------------------------------------------------------
  # 제안서 HTML (A4 가로, 쪽마다 한 장)
  # ------------------------------------------------------------------
  module Html
    LIGHT = { 'down' => ['다운라이트', '#e8532b'], 'multi' => ['멀티 매입등', '#1f66d1'], 'edge' => ['엣지등', '#2f9e63'],
              'fan' => ['실링팬', '#8a5fd0'], 'wall' => ['벽등', '#b9860b'],
              'line' => ['라인조명', '#d9a400'], 'rail' => ['마그네틱', '#3a3f47'] }.freeze

    def self.e(s)
      DabinProposal.esc(s)
    end

    def self.chip(rgb)
      return '—' unless rgb
      %(<span class="chip" style="background:rgb(#{rgb.join(',')})"></span>)
    end

    def self.head(d, title, no, total)
      %(<div class="top"><h1>인테리어 제안서<small>#{e(title)}</small></h1><div class="meta">#{e(d['client'])}#{d['addr'].to_s.empty? ? '' : " · #{e(d['addr'])}"}<br>공사기간: #{d['period'].to_s.empty? ? '—' : e(d['period'])} · #{no} / #{total} 쪽</div></div>)
    end

    NOTICE = '※ 본 제안서의 내용은 현장 상황에 따라 변경될 수 있습니다.'.freeze

    def self.foot(d, no, total)
      %(<div class="foot"><span>다빈인테리어 · 작성일 #{e(d['date'])}</span><span class="warn">#{NOTICE}</span><span class="pg">#{no} / #{total}</span></div>)
    end

    def self.zone(d, z, no, total)
      fins = z['fins'].map { |f| %(<tr><td class="g">#{e(f['surf'])}</td><td>#{f['kind'].to_s.empty? ? '<span class="un">종류 미지정</span>' : e(f['kind'])}</td><td>#{e(f['name'])}</td><td>#{chip(f['rgb'])}</td></tr>) }.join
      lights = z['lights'].map { |k, n, c| %(<tr><td class="g">#{e((LIGHT[k] || ['조명'])[0])}</td><td>#{e(n)}</td><td class="n">#{c}</td></tr>) }.join
      prods = z['prods'].map { |k, n, c| %(<tr><td class="g">#{e(k)}</td><td>#{e(n)}</td><td class="n">#{c}</td></tr>) }.join
      reuse = z['reuse'].map { |k, n| %(<tr class="re"><td class="g">#{e(k.to_s.empty? ? '기존' : k)}</td><td>#{e(n)}</td><td>재사용</td></tr>) }.join
      none = '<tr><td colspan="4" class="none">이 장면에서 읽힌 것이 없습니다</td></tr>'
      note = z['note'].to_s.strip.empty? ? '' : %(<div class="note"><b>고객 요청 · 설명</b><p>#{e(z['note']).gsub("\n", '<br>')}</p></div>)
      <<-PAGE
<div class="page">#{head(d, z['name'], no, total)}
<div class="body"><div class="left"><div class="shot"><span class="cap">#{e(z['name'])}</span><img src="#{e(z['img'])}"></div>#{note}</div>
<div class="right">
<h2>마감재</h2><table><tr><th>면</th><th>종류</th><th>자재명</th><th>색</th></tr>#{fins.empty? ? none : fins}</table>
<h2 class="lt">조명</h2><table><tr><th class="lt">종류</th><th class="lt">제품명</th><th class="lt r">수량</th></tr>#{lights.empty? ? none : lights}</table>
#{prods.empty? ? '' : %(<h2 class="et">그 밖에 들어가는 것</h2><table><tr><th class="et">구분</th><th class="et">제품명</th><th class="et r">수량</th></tr>#{prods}</table>)}
#{reuse.empty? ? '' : %(<h2 class="re">재사용 항목</h2><table><tr><th class="re">구분</th><th class="re">내용</th><th class="re">비고</th></tr>#{reuse}</table>)}
</div></div>#{foot(d, no, total)}</div>
      PAGE
    end

    def self.build(d)
      zones = d['zones'] || []
      total = 4 + zones.size
      lt = d['lights'] || { 'items' => [], 'table' => [] }
      marks = lt['items'].map do |it|
        col = (LIGHT[it['kind']] || ['조명', '#e8532b'])[1]
        %(<i class="mk #{it['kind'] == 'multi' ? 'bar' : ''} #{%w[fan edge].include?(it['kind']) ? 'big' : ''}" style="left:#{(it['x'] * 100).round(2)}%;top:#{(it['y'] * 100).round(2)}%;background:#{col}"></i>)
      end.join
      ltab = lt['table'].map { |k, n, c| col = (LIGHT[k] || ['조명', '#e8532b']); %(<tr><td class="g"><i class="dot" style="background:#{col[1]}"></i>#{e(col[0])}</td><td>#{e(n)}</td><td class="n">#{c}</td></tr>) }.join
      ltab = '<tr><td colspan="3" class="none">소스넣기 루비로 넣은 조명이 없습니다</td></tr>' if ltab.empty?
      pages = []
      pages << <<-PAGE
<div class="page cover"><div class="cv"><p class="co">다빈인테리어</p><h1>인테리어 제안서</h1>
<table class="ct"><tr><td>고객</td><td>#{e(d['client'])}</td></tr><tr><td>주소</td><td>#{e(d['addr'])}</td></tr><tr><td>공사기간</td><td>#{e(d['period'])}</td></tr><tr><td>작성일</td><td>#{e(d['date'])}</td></tr></table></div>#{foot(d, 1, total)}</div>
      PAGE
      pages << %(<div class="page">#{head(d, '평면도', 2, total)}<div class="full"><img src="#{e(d['plan'])}"></div>#{foot(d, 2, total)}</div>)
      pages << %(<div class="page">#{head(d, '아이소메트릭', 3, total)}<div class="full"><img src="#{e(d['iso'])}"></div>#{foot(d, 3, total)}</div>)
      pages << <<-PAGE
<div class="page">#{head(d, '전체 조명 배치도', 4, total)}
<div class="body"><div class="left wide"><div class="lmap"><img src="#{e(d['plan'])}">#{marks}</div></div>
<div class="right slim"><h2 class="lt">조명 수량</h2><table><tr><th class="lt">종류</th><th class="lt">제품명</th><th class="lt r">수량</th></tr>#{ltab}</table></div></div>#{foot(d, 4, total)}</div>
      PAGE
      zones.each_with_index { |z, i| pages << zone(d, z, 5 + i, total) }
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><title>인테리어 제안서 - #{e(d['client'])}</title><style>
@page{size:A4 landscape;margin:0}
*{box-sizing:border-box;-webkit-print-color-adjust:exact;print-color-adjust:exact}
body{margin:0;background:#d9dde3;font-family:'Malgun Gothic','Noto Sans CJK KR',sans-serif;color:#22262c}
.bar{position:sticky;top:0;z-index:9;background:#22262c;color:#fff;padding:10px 18px;font-size:14px;display:flex;align-items:center;gap:14px}
.bar button{font-family:inherit;font-size:14px;padding:7px 18px;border:0;border-radius:8px;background:#1f66d1;color:#fff;font-weight:bold;cursor:pointer}
.page{width:297mm;height:210mm;background:#fff;margin:6mm auto;padding:9mm 11mm 7mm;position:relative;overflow:hidden;page-break-after:always;box-shadow:0 2px 10px rgba(0,0,0,.18)}
.top{display:flex;align-items:flex-end;border-bottom:.8mm solid #22262c;padding-bottom:3mm}
.top h1{font-size:7.6mm;margin:0;letter-spacing:-.3mm}.top h1 small{font-size:4.2mm;font-weight:normal;color:#4c5562;margin-left:3.5mm;letter-spacing:0}
.top .meta{margin-left:auto;text-align:right;font-size:3.3mm;color:#4c5562;line-height:1.7}
.body{display:flex;gap:6mm;margin-top:4mm;height:160mm}
.left{width:160mm}.left.wide{width:190mm}.right{flex:1;min-width:0}.right.slim{flex:1}
.shot{position:relative;border:.3mm solid #c9ced6;border-radius:1.5mm;overflow:hidden;background:#fff}
.shot img{display:block;width:100%;height:90mm;object-fit:cover}
.cap{position:absolute;left:3mm;top:2.5mm;background:rgba(20,24,30,.78);color:#fff;font-size:3.6mm;padding:1mm 3.2mm;border-radius:4mm;font-weight:bold}
.note{margin-top:3.5mm;border:.3mm solid #f0cfc4;background:#fff8f5;border-radius:2mm;padding:3mm 3.5mm}
.note b{font-size:3.6mm;color:#c2441f}.note p{margin:1.5mm 0 0;font-size:3.4mm;line-height:1.65;color:#3b4654}
.full{height:162mm;margin-top:4mm;display:flex;align-items:center;justify-content:center}.full img{max-width:100%;max-height:100%}
.lmap{position:relative;border:.3mm solid #c9ced6;border-radius:1.5mm;background:#fff}.lmap img{display:block;width:100%;opacity:.55}
.mk{position:absolute;width:2.6mm;height:2.6mm;border-radius:50%;margin:-1.3mm 0 0 -1.3mm;border:.3mm solid #fff;box-shadow:0 0 0 .2mm rgba(0,0,0,.45)}
.mk.big{width:5mm;height:5mm;margin:-2.5mm 0 0 -2.5mm}.mk.bar{width:6mm;height:2.4mm;border-radius:.7mm;margin:-1.2mm 0 0 -3mm}
.dot{display:inline-block;width:2.6mm;height:2.6mm;border-radius:50%;margin-right:1.5mm;vertical-align:middle}
h2{font-size:4.1mm;margin:0 0 1.8mm;padding-left:2.2mm;border-left:1.3mm solid #22262c}
h2.lt{border-color:#e0a21a;margin-top:3.5mm}h2.et{border-color:#5d6877;margin-top:3.5mm}h2.re{border-color:#2f9e63;margin-top:3.5mm}
.right.slim h2.lt{margin-top:0}
table{width:100%;border-collapse:collapse;font-size:3.3mm}
th{background:#22262c;color:#fff;font-weight:normal;padding:1.3mm 2mm;text-align:left;font-size:3.1mm}
th.lt{background:#8a6a12}th.et{background:#5d6877}th.re{background:#2f7f55}th.r{text-align:right}
td{padding:1.3mm 2mm;border-bottom:.2mm solid #e3e6eb;vertical-align:middle}
td.g{font-weight:bold;color:#4c5562;background:#f6f7f9;white-space:nowrap}td.n{text-align:right;width:14mm}
td.none{color:#8b94a1;text-align:center}
tr.re td{background:#f1faf4}tr.re td.g{background:#e3f4ea;color:#2f7f55}
.un{color:#b0541f;font-size:3mm}
.chip{display:inline-block;width:8mm;height:4mm;border-radius:.8mm;border:.2mm solid #b9bfc8;vertical-align:middle}
.foot{position:absolute;left:11mm;right:11mm;bottom:5mm;display:flex;font-size:3mm;color:#6a7380;border-top:.2mm solid #d5d9df;padding-top:1.8mm}.foot .warn{margin:0 auto;color:#b0441f;font-weight:bold}.foot .pg{font-weight:bold;color:#22262c;font-size:3.4mm}
.cover .cv{height:170mm;display:flex;flex-direction:column;justify-content:center;padding-left:14mm}
.cover .co{font-size:5mm;color:#4c5562;margin:0 0 3mm;letter-spacing:.5mm}.cover h1{font-size:19mm;margin:0 0 14mm;letter-spacing:-.8mm}
.ct{width:150mm;font-size:4.6mm}.ct td{padding:2.6mm 3mm;border-bottom:.2mm solid #cfd4db}.ct td:first-child{width:32mm;color:#4c5562;font-weight:bold}
@media print{body{background:#fff}.bar{display:none}.page{margin:0;box-shadow:none}}
</style></head><body>
<div class="bar"><b>인테리어 제안서</b> · #{pages.size}쪽 <button onclick="window.print()">인쇄 · PDF로 저장</button><span style="opacity:.75">PDF로 저장할 때: 용지 A4 · 방향 가로 · 여백 없음 · "배경 그래픽" 켜기</span></div>
#{pages.join("\n")}
</body></html>
      HTML
    end
  end

  # ------------------------------------------------------------------
  # PDF 로 내보내기: 윈도우에 깔려 있는 엣지(없으면 크롬)를 화면 없이 돌려 제안서.html 을 A4 가로 PDF 로 찍는다
  # ------------------------------------------------------------------
  module Pdf
    def self.browser
      roots = [ENV['ProgramFiles(x86)'], ENV['ProgramFiles'], ENV['LOCALAPPDATA']].compact
      names = ['Microsoft/Edge/Application/msedge.exe', 'Google/Chrome/Application/chrome.exe']
      names.each do |n|
        roots.each do |r|
          f = File.join(r.tr('\\', '/'), n)
          return f if File.exist?(f)
        end
      end
      nil
    end

    # 성공하면 PDF 경로, 못 만들면 nil
    def self.make(html, pdf)
      exe = browser
      return nil unless exe
      require 'win32ole'
      File.delete(pdf) if File.exist?(pdf)
      tmp = File.join((ENV['TEMP'] || ENV['TMP'] || File.dirname(html)).tr('\\', '/'), 'dabin_proposal_pdf')
      win = lambda { |f| f.tr('/', '\\') }
      url = 'file:///' + html.tr('\\', '/').gsub(' ', '%20')
      cmd = %("#{win.call(exe)}" --headless --disable-gpu --no-pdf-header-footer --no-first-run --user-data-dir="#{win.call(tmp)}" --print-to-pdf="#{win.call(pdf)}" "#{url}")
      WIN32OLE.new('WScript.Shell').Run(cmd, 0, true)
      File.exist?(pdf) && File.size(pdf) > 1000 ? pdf : nil
    rescue StandardError => e
      DabinProposal.log("PDF 오류: #{e.class}: #{e.message}")
      nil
    end
  end

  # ------------------------------------------------------------------
  # 설정창: 고객 이름·주소·공사기간, 넣을 장면과 장면별 설명
  # ------------------------------------------------------------------
  module Panel
    def self.show
      model = Sketchup.active_model
      @dlg.close if @dlg && @dlg.visible?
      @dlg = UI::HtmlDialog.new(dialog_title: '제안서', preferences_key: 'DabinProposal1', width: 560, height: 760, resizable: true, style: UI::HtmlDialog::STYLE_DIALOG)
      dlg = @dlg
      dlg.add_action_callback('make') do |_ctx, json|
        v = begin
          JSON.parse(json.to_s)
        rescue StandardError
          {}
        end
        %w[client addr period].each { |k| model.set_attribute(DICT, k, v[k].to_s) }
        notes = {}
        (v['zones'] || []).each { |z| notes[z['name'].to_s] = z['note'].to_s }
        model.set_attribute(DICT, 'notes', notes.to_json)
        model.set_attribute(DICT, 'off', (v['off'] || []).to_json)
        # 버튼을 누른 그 자리에서 바로 하지 않고, 한 박자 뒤에 단계별로 시작한다 (스케치업이 꺼지는 것을 막는다)
        UI.start_timer(0.2, false) do
          begin
            Make.start(model, v, v['zones'] || []) do |dir, err|
              if dir
                file = File.join(dir, '제안서.html')
                safe = v['client'].to_s.gsub(%r{[\\/:*?"<>|]}, ' ').strip
                pdf = File.join(dir, "제안서#{safe.empty? ? '' : "_#{safe}"}.pdf")
                made = Pdf.make(file, pdf)
                # 전에 만든 PDF 가 열려 있어 못 덮어쓴 경우 → 시간을 붙인 새 이름으로 한 번 더
                made ||= Pdf.make(file, pdf.sub(/\.pdf\z/, "_#{Time.now.strftime('%H%M%S')}.pdf")) if Pdf.browser
                UI.openURL('file:///' + (made || file).tr('\\', '/').gsub(' ', '%20'))
                DabinProposal.log("PDF: #{made || '못 만듦 (브라우저 인쇄로 대신)'}")
                dlg.execute_script("done(#{dir.tr('/', '\\').to_json}, #{made ? 'true' : 'false'})") if dlg.visible?
              else
                UI.messagebox("제안서를 만들지 못했습니다.\n#{err}")
                dlg.execute_script('done(null)') if dlg.visible?
              end
            end
          rescue StandardError => e
            DabinProposal.log("오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
            UI.messagebox("제안서를 만들지 못했습니다.\n#{e.class}: #{e.message}")
            dlg.execute_script('done(null)') if dlg.visible?
          end
        end
      end
      dlg.add_action_callback('folder') { |_ctx, dir| UI.openURL('file:///' + dir.to_s.tr('\\', '/').gsub(' ', '%20')) }
      dlg.set_html(html(model))
      dlg.center
      dlg.show
    end

    def self.html(model)
      notes = begin
        JSON.parse(model.get_attribute(DICT, 'notes', '{}').to_s)
      rescue StandardError
        {}
      end
      off = begin
        JSON.parse(model.get_attribute(DICT, 'off', '[]').to_s)
      rescue StandardError
        []
      end
      zones = model.pages.map { |p| { name: p.name.to_s, note: notes[p.name.to_s].to_s, on: !off.include?(p.name.to_s) } }
      init = { client: model.get_attribute(DICT, 'client', '').to_s, addr: model.get_attribute(DICT, 'addr', '').to_s,
               period: model.get_attribute(DICT, 'period', '').to_s, zones: zones }
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}body{margin:0;font-family:'Malgun Gothic',sans-serif;font-size:13px;background:#eef1f5;color:#1f2733}
.head{padding:12px 16px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.box{margin:10px 12px;padding:12px;background:#fff;border:1px solid #dde2ea;border-radius:10px}
.box h4{margin:0 0 8px;font-size:13px;color:#1857c2}
.f{display:flex;align-items:center;gap:8px;margin-bottom:8px}.f:last-child{margin-bottom:0}.f label{width:66px;font-weight:bold;color:#5d6877}
input[type=text],textarea{flex:1;font-family:inherit;font-size:13px;padding:6px 8px;border:1px solid #c3cad6;border-radius:6px}
textarea{width:100%;height:44px;resize:vertical;margin-top:5px}
.z{border-top:1px solid #eef1f5;padding:8px 0}.z:first-of-type{border-top:0}.z b{font-size:13px}
.tip{color:#6a7482;font-size:12px;line-height:1.65}
.foot{position:sticky;bottom:0;background:#eef1f5;padding:10px 12px;display:flex;gap:8px;justify-content:flex-end;align-items:center}
button{font-family:inherit;font-size:14px;padding:9px 20px;border-radius:9px;border:1px solid #1f66d1;background:#1f66d1;color:#fff;font-weight:bold;cursor:pointer}
button:disabled{background:#9fb3cf;border-color:#9fb3cf;cursor:default}
#msg{margin-right:auto;font-size:12px;color:#2f7f55}
</style></head><body>
<div class="head">제안서</div>
<div class="box"><h4>고객 정보 (모든 쪽 위에 들어갑니다)</h4>
  <div class="f"><label>고객 이름</label><input type="text" id="client"></div>
  <div class="f"><label>주소</label><input type="text" id="addr"></div>
  <div class="f"><label>공사기간</label><input type="text" id="period" placeholder="예: 2027-01-05 ~ 2027-02-10"></div>
</div>
<div class="box"><h4>자동으로 들어가는 쪽</h4><div class="tip">표지 → 평면도(천장 숨김) → 아이소메트릭(천장 숨김 · 배경 투명) → 전체 조명 배치도 → 아래 구역들<br>모델을 고친 뒤에는 이 버튼을 다시 누르면 지금 모델 그대로 새로 만들어집니다 (고객 정보와 설명은 기억합니다). PDF 로도 저장됩니다.</div></div>
<div class="box"><h4>구역 (저장해 둔 장면 순서대로 한 쪽씩)</h4><div id="zones"></div></div>
<div class="foot"><span id="msg"></span><button id="go" onclick="go()">제안서 만들기</button></div>
<script>
var S=#{init.to_json};
function el(i){return document.getElementById(i);}
function esc(s){return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/"/g,'&quot;');}
el('client').value=S.client;el('addr').value=S.addr;el('period').value=S.period;
var h='';
if(!S.zones.length)h='<div class="tip">저장해 둔 장면이 없습니다. 지금은 표지·평면도·아이소메트릭·조명 배치도만 만들어집니다.<br>구역 쪽을 넣으려면 보여 줄 화면을 장면(Scene)으로 저장해 주세요. 장면 이름이 그 쪽의 제목이 됩니다 (예: 현관, 거실 1, 거실 2).</div>';
S.zones.forEach(function(z,i){h+='<div class="z"><label><input type="checkbox" id="on'+i+'"'+(z.on?' checked':'')+'> <b>'+esc(z.name)+'</b></label><textarea id="nt'+i+'" placeholder="고객 요청 · 설명 (적으면 그 쪽에 들어갑니다. 비워 둬도 됩니다)">'+esc(z.note)+'</textarea></div>';});
el('zones').innerHTML=h;
function go(){var zs=[],off=[];S.zones.forEach(function(z,i){if(el('on'+i).checked)zs.push({name:z.name,note:el('nt'+i).value});else off.push(z.name);});
  el('go').disabled=true;el('msg').textContent='화면을 캡처하는 중입니다… 잠시 기다려 주세요.';
  setTimeout(function(){sketchup.make(JSON.stringify({client:el('client').value,addr:el('addr').value,period:el('period').value,zones:zs,off:off}));},60);}
function done(dir,pdf){el('go').disabled=false;if(dir){el('msg').innerHTML=(pdf?'PDF 로 만들어 열었습니다. ':'PDF 를 자동으로 못 만들어 브라우저에 열었습니다 (위쪽 "인쇄 · PDF로 저장" 버튼). ')+'<a href="#" id="fd">저장 폴더 열기</a>';el('fd').onclick=function(){sketchup.folder(dir);return false;};}else{el('msg').textContent='';}}
</script></body></html>
      HTML
    end
  end

  def self.start
    Panel.show
  rescue StandardError => e
    log("설정창 오류: #{e.class}: #{e.message}")
    UI.messagebox("제안서 창을 열지 못했습니다.\n#{e.message}")
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    dir = File.dirname(__FILE__)
    menu = UI.menu('Extensions').add_submenu('제안서')
    tb = UI::Toolbar.new('제안서')
    cmd = UI::Command.new('제안서 만들기') { DabinProposal.start }
    icon = File.join(dir, 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '제안서 만들기'
    cmd.status_bar_text = '고객 정보를 적고 누르면 평면도·아이소메트릭·조명 배치도·구역별 쪽을 자동으로 캡처해 A4 가로 제안서를 만듭니다.'
    menu.add_item(cmd)
    tb.add_item(cmd)
    tb.restore
  end
end

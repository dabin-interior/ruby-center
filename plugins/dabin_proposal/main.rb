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

  # 업체명: 한 번 적어 두면 다른 모델에서도 그대로 쓴다 (비우면 다빈인테리어)
  def self.company
    c = Sketchup.read_default(DICT, 'company', '').to_s.strip
    c.empty? ? '다빈인테리어' : c
  end

  # 업체 로고: 고른 그림을 루비 폴더에 복사해 두고 쓴다 (원래 파일을 옮기거나 지워도 남는다) → 파일 자리 또는 nil
  def self.logo
    f = Sketchup.read_default(DICT, 'logo', '').to_s
    !f.empty? && File.exist?(f) ? f : nil
  end

  def self.file_url(f)
    f && File.exist?(f) ? 'file:///' + f.tr('\\', '/').gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23') + "?#{File.mtime(f).to_i}" : nil
  end

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  # 마감재 종류: 재질 이름에 이 낱말이 들어 있으면 그 종류로 본다 (앞에 있는 것이 먼저)
  FINISH = [['미시공', '재사용'], ['시공 부위', '재사용'], ['시공부위', '재사용'], ['재사용', '재사용'], ['타일', '타일'], ['필름', '필름'], ['도배', '도배'], ['벽지', '도배'], ['마루', '마루'], ['장판', '장판'],
            ['페인트', '페인트'], ['도장', '페인트'], ['대리석', '석재'], ['석재', '석재'], ['우드', '목재'], ['목재', '목재'], ['유리', '유리'], ['거울', '거울']].freeze

  # 다빈 루비가 물건에 적어 둔 표시 → 제안서의 구분
  KINDS = { 'DabinFurniture' => '가구', 'DabinAppliance' => '가전', 'DabinArch' => '문', 'DabinDoorFit' => '문', 'DabinJungmun' => '문',
            'DabinCurtain' => '커튼', 'DabinBaseboard' => '몰딩', 'DabinCove' => '간접등', 'DabinWell' => '천장' }.freeze

  def self.esc(s)
    s.to_s.gsub('&', '&amp;').gsub('<', '&lt;').gsub('>', '&gt;').gsub('"', '&quot;')
  end

  # 재질 이름 → [종류, 보여 줄 이름]. 종류를 모르면 [nil, 이름]
  # 이름이 없는 재질인가: 스케치업이 자동으로 붙인 이름(Material3 · 재질1 · Color A01 · <auto> · [Color_005] · 0128_White 같은 기본 색상표)이거나 비어 있는 것.
  #   이런 재질은 제안서 어디에도 적지 않는다 (마감재로 정한 것이 아니므로)
  def self.no_name_mat?(name)
    n = name.to_s.strip
    n.empty? || n =~ /\A(Material|재질|Colou?r|색상)[\s_]*[A-Z]?\d*\z/i || n =~ /\A[<\[]/ || n =~ /\A\d{3,4}_/ || n =~ /\A[\d\s_\-#.]+\z/ ? true : false
  end

  def self.finish(name)
    n = name.to_s.strip
    kind = nil
    FINISH.each do |word, k|
      next unless n.include?(word)
      kind = k
      break
    end
    show = n.sub(/\A(미시공|재사용|타일|필름|도배|벽지|마루|장판|페인트|도장)\s*[_\-:·]\s*/, '').strip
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
          name = name.sub(/ \(켜짐[^)]*\)(#\d+)?\z/, '')          # 조명을 켜 둔 동안의 소스 이름(… (켜짐 전구색))은 원래 제품 이름으로 읽는다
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
      by_name(e)
    rescue StandardError
      nil
    end

    # 직접 만든 가구를 알아보는 이름 낱말
    FURN_WORD = /가구|하부장|상부장|키큰장|붙박이장|신발장|화장대|아일랜드|싱크대|수납장|장식장|옷장|장롱|책장|거실장|티비장|TV장|냉장고장|팬트리|파우더장|현관장|선반장|다용도장|세탁기장/i

    # 이 묶음 안(두 겹까지)에 가구 루비로 만든 가구가 들어 있는가
    def self.hold_furn?(e, depth = 0)
      e.definition.entities.any? do |x|
        next false unless x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)
        x.get_attribute('DabinFurniture', 'kind') || x.get_attribute('DabinFurniture', 'leg') || x.get_attribute('DabinAppliance', 'item') || (depth < 1 && hold_furn?(x, depth + 1))
      end
    rescue StandardError
      false
    end

    # 다빈 루비로 만들지 않은 것도 이름으로 알아본다 (직접 만든 문 · 걸레받이 · 몰딩).
    #   묶음 이름이 "…문"(현관문 · 방문 · 중문 · 화장실 문 900×2100 …)이나 "도어"로 끝나면 문, "걸레받이" · "몰딩"이 들어 있으면 몰딩으로 본다.
    #   소스 보관함 제품(도어락 같은 것)과 문턱 · 문선 · 창문은 문이 아니다. 샤시는 이름에 샤시 · 창호가 있으면 원래 알아본다.
    # 직접 만든 것을 넣어 둔 태그 이름 (태그 없음이거나 다빈 루비가 만든 것이면 '')
    def self.tag_word(e)
      return '' if [e, e.definition].any? { |x| (ds = x.attribute_dictionaries) && ds.any? { |d| d.name.to_s.start_with?('Dabin', 'DABIN') } }
      ly = e.layer
      return '' if ly.nil? || ly == e.model.layers[0]
      ly.name.to_s.strip
    rescue StandardError
      ''
    end

    def self.by_name(e)
      return nil unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
      nm = e.name.to_s.strip
      nm = e.definition.name.to_s.sub(/\s*#\d+\z/, '').strip if nm.empty? && e.is_a?(Sketchup::ComponentInstance)
      own = nm
      tg = tag_word(e)
      nm = tg if !tg.empty? && (nm.empty? || nm =~ NO_NAME || by_word(nm).nil?) && by_word(tg)      # 이름으로 못 알아보면 태그 이름으로 알아본다
      return nil if nm.empty? || nm =~ NO_NAME
      return nil if !own.empty? && lib_names.include?(own.unicode_normalize(:nfc))
      return nil unless (e.get_attribute('DabinLibrary', 'src') || e.definition.get_attribute('DabinLibrary', 'src')).to_s.empty?
      return nil if lib_names.include?(nm.unicode_normalize(:nfc))
      k = by_word(nm)
      return nil if k.nil? || (k == '가구' && hold_furn?(e))          # 직접 만든 가구: 그 안의 문 · 몰딩은 가구의 일부다
      [k, nm, nil]
    rescue StandardError
      nil
    end

    def self.by_word(nm)
      return '가구' if nm =~ FURN_WORD
      return '몰딩' if nm =~ /걸레받이|몰딩/
      return '문' if nm =~ /(문|도어)[\s_\-]*[\d×xX*\s]*\z/ && nm !~ /문턱|문선|창문|문틀\s*없|질문|주문/
      nil
    end

    # 모델 안의 모든 물건을 돈다 (숨긴 것·꺼진 태그는 건너뛴다). blk 가 :stop 을 돌려주면 그 안으로는 안 들어간다
    def self.walk(ents, tr, depth, &blk)
      ents.each do |e|
        next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        next if e.hidden? || (!e.layer.visible? && !e.get_attribute('DabinCove', 'cove'))          # 간접등은 꺼 두었어도(간접등 태그가 꺼져 있어도) 읽는다
        wt = tr * e.transformation
        next if blk.call(e, wt) == :stop
        walk(e.definition.entities, wt, depth + 1, &blk) if depth < 3
      end
    end

    # 소스넣기 루비로 넣지 않은 조명도 이름으로 알아본다:
    #   물건 이름(그룹·컴포넌트 이름)이나, 그 물건에 칠한 재질 이름에 조명 낱말(매립등·다운라이트·라인등…)이 있으면 조명으로 본다
    #   물건 이름이 있으면 그 이름을 그대로 쓰고, 이름이 없으면(Group#8 같은 것) 재질 낱말 + 크기로 이름을 만든다 → [이름, 종류]
    LIGHT_WORD = /매립등|다운\s*라이트|라인\s*조명|라인등|간접등|펜던트|실링등|레일등|스팟등|벽등|조명|down\s*light/i
    NO_NAME = /\A(Group|그룹|组|Component|컴포넌트|구성\s*요소|Untitled|제목\s*없음|무제)\s*#?\d*(\s*#\s*\d+)?\z/i

    def self.generic_light(e)
      d = e.definition
      @gl ||= {}
      key = [d, e.is_a?(Sketchup::Group) ? e.name.to_s : '']
      return @gl[key] if @gl.key?(key)
      b = d.bounds
      dims = [b.width.to_f, b.depth.to_f, b.height.to_f].map { |v| v / MM }
      res = nil
      if dims.max <= 3000.0 && dims.min <= 250.0 && dims.max >= 20.0
        own = [e.is_a?(Sketchup::Group) ? e.name.to_s : '', d.name.to_s].find { |n| !n.empty? && n !~ NO_NAME && n =~ LIGHT_WORD }
        faces = d.entities.grep(Sketchup::Face)
        mw = nil
        faces.each do |f|
          [f.material, f.back_material].compact.each { |m| mw ||= m.display_name.to_s[LIGHT_WORD] }
          break if mw
        end
        mw ||= (e.material ? e.material.display_name.to_s[LIGHT_WORD] : nil)
        if own || mw
          flat = dims.sort
          long = flat[2] > 6.0 * [flat[1], 1.0].max
          kind = (long || (own || mw) =~ /라인|간접/) ? 'line' : 'down'
          if own
            res = [own, kind]
          elsif kind == 'line'
            res = ["라인조명 (폭 #{(flat[1] / 5.0).round * 5}mm)", kind]
          else
            dia = (flat[2] / 5.0).round * 5
            inch = if dia <= 80 then '2인치 ' elsif dia <= 105 then '3인치 ' elsif dia <= 135 then '4인치 ' elsif dia <= 185 then '6인치 ' else '' end
            big = faces.max_by { |f| f.area }
            shape = big && big.outer_loop.edges.size > 8 ? '원형' : '사각'
            word = mw =~ /조명\z/ ? '매립등' : mw.gsub(/\s+/, '')
            res = ["#{inch}#{shape} #{word} (#{dia}mm)", kind]
          end
        end
      end
      @gl[key] = res
    rescue StandardError
      nil
    end

    # 등기구 색상: 그 물건에서 가장 넓게 칠해진 재질(빛 나는 면은 빼고)의 이름과 색 → [색 이름, [r, g, b]]
    COLOR_WORD = [[/흰색|화이트|백색|white/i, '흰색'], [/검정|검은|블랙|흑색|black/i, '검정'], [/회색|그레이|gr[ae]y/i, '회색'], [/실버|은색|silver|stainless|스텐/i, '실버'],
                  [/골드|금색|gold|brass|황동/i, '골드'], [/우드|나무|wood|월넛|오크/i, '우드'], [/베이지|아이보리|beige|ivory/i, '베이지']].freeze

    def self.body_color(defn)
      @bc ||= {}
      return @bc[defn] if @bc.key?(defn)
      area = Hash.new(0.0)
      grab = lambda do |ents, depth, inherit|
        ents.each do |x|
          if x.is_a?(Sketchup::Face)
            m = x.material || inherit
            area[m] += x.area if m && m.display_name.to_s !~ /빛|발광|glow|emit|light|유리|glass/i
          elsif depth < 3 && (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance))
            grab.call(x.definition.entities, depth + 1, x.material || inherit)
          end
        end
      end
      grab.call(defn.entities, 0, nil)
      m = area.max_by { |_, a| a }
      res = nil
      if m
        c = m[0].color
        rgb = [c.red, c.green, c.blue]
        word = COLOR_WORD.find { |re, _| m[0].display_name.to_s =~ re }
        lum = (rgb[0] * 0.3 + rgb[1] * 0.59 + rgb[2] * 0.11)
        sat = rgb.max - rgb.min
        label = word ? word[1] : (sat > 60 ? '' : (lum >= 190 ? '흰색' : lum <= 75 ? '검정' : '회색'))
        res = [label, rgb]
      end
      @bc[defn] = res
    rescue StandardError
      nil
    end

    # 다빈 간접등: 이름 "간접등 전구색 1250" → 빛 색과 길이, 평면도에 선으로 그릴 양 끝
    TEMP = { 'warm' => '전구색 3000K', 'soft' => '온백색 3500K', 'neutral' => '주백색 4000K', 'cool' => '주광색 6500K' }.freeze
    COVE_RGB = { '전구색' => [255, 186, 84], '주백색' => [255, 218, 140], '주광색' => [176, 216, 255] }.freeze

    def self.cove(e, wt)
      return nil unless e.get_attribute('DabinCove', 'cove')
      cname = COVE_RGB.keys.find { |k| e.name.to_s.include?(k) }
      b = e.definition.bounds
      ax = [[b.width, X_AXIS], [b.depth, Y_AXIS], [b.height, Z_AXIS]].max_by { |l, _| l.to_f }
      c = b.center
      h = Geom::Vector3d.new(ax[1].x * ax[0].to_f / 2.0, ax[1].y * ax[0].to_f / 2.0, ax[1].z * ax[0].to_f / 2.0)
      len = e.get_attribute('DabinCove', 'len', ax[0].to_f / MM).to_f
      pa = c.offset(h.reverse); pb = c.offset(h)
      # 등이 놓인 선 = 빛 면에서 길이가 "등 길이"인 모서리 (번짐이 등보다 길어도, 어느 방향으로 그렸어도 맞다). 둘 중 무늬가 밝은 쪽(등 쪽)
      f = e.definition.entities.grep(Sketchup::Face).max_by { |x| x.area }
      if f
        eds = f.edges.select { |d| (d.length.to_f / MM - len).abs < 2.0 }
        eds = f.edges.sort_by { |d| (d.length.to_f / MM - len).abs }.first(2) if eds.empty?
        uvh = (f.get_UVHelper(true, false) rescue nil)
        ed = eds.min_by { |d| uvh ? ((uvh.get_front_UVQ(d.start.position).to_a[1].to_f + uvh.get_front_UVQ(d.end.position).to_a[1].to_f) rescue 0.0) : 0.0 }
        (pa = ed.start.position; pb = ed.end.position) if ed
      end
      ['간접등', 'cove', wt * Geom.linear_combination(0.5, pa, 0.5, pb), e, wt, (cname ? ['', COVE_RGB[cname]] : nil),
       { 'len' => len, 'a' => wt * pa, 'b' => wt * pb }, cname]
    rescue StandardError
      nil
    end

    # 모델 전체의 조명 [이름, 종류, 모델 좌표, 물건, 놓인 자리, [색 이름, rgb], 그 밖]
    def self.lights(model)
      out = []
      @gl = {}
      @bc = {}
      walk(model.entities, Geom::Transformation.new, 0) do |e, wt|
        pr = product(e)
        unless pr
          gl = generic_light(e)
          next unless gl
          out << [gl[0], gl[1], wt * e.definition.bounds.center, e, wt, body_color(e.definition)]
          next :stop
        end
        next if pr[0] == '가구'          # 가구 안에 넣은 간접등·조명도 찾으려고 가구 속으로는 들어가 본다
        cv = pr[0] == '간접등' ? cove(e, wt) : nil
        out << cv if cv
        # 천장설비(환기 디퓨저 · 스프링클러 · 스피커 · 환풍기)는 조명이 아니다 → 조명 배치도와 조명 수량에 넣지 않는다
        out << [pr[1], pr[2], wt.origin, e, wt, body_color(e.definition), nil, TEMP[e.get_attribute('DabinLight', 'temp').to_s]] if pr[0] == '조명' && pr[2].to_s != 'equip'
        :stop
      end
      # 집 밖 멀리 떨어져 있는 것은 이 집의 조명이 아니다 (수량에 세지 않고, 배치도에도 찍지 않는다).
      #   배치도 그림 밖에 점이 찍히면 PDF 전체가 그 점까지 들어오도록 작게 줄어든다
      hb = Make.visible_bounds(model)
      pad = 1000.0 * MM
      out = out.select do |l|
        q = l[2]
        q.x >= hb.min.x - pad && q.x <= hb.max.x + pad && q.y >= hb.min.y - pad && q.y <= hb.max.y + pad && q.z >= hb.min.z - pad && q.z <= hb.max.z + pad
      end
      out.select { |l| l[1] == 'cove' }.each_with_index { |l, i| l[6]['no'] = i + 1 }      # 간접등은 하나씩 번호를 붙인다 (배치도의 번호 = 표의 번호)
      out
    end

    # ------------------------------------------------------------------
    # 가구 (가구 루비로 만든 것): 가구마다 한 쪽씩 쓰려고, 색과 그 안에 들어간 것(싱크볼·수전·식기세척기…)을 읽는다
    # ------------------------------------------------------------------
    FURN_KIND = { 'lower' => '하부장', 'island' => '아일랜드', 'set' => '하부장', 'shoeset' => '붙박이장', 'closetset' => '붙박이장', 'vanityset' => '붙박이장', 'tallset' => '키큰장', 'upperset' => '상부장', 'upper' => '상부장', 'tall' => '키큰장', 'closet' => '붙박이장' }.freeze

    # 재질 → [이름, [r, g, b]] (가구 루비의 기본 재질이면 "기본색"이라고 적는다)
    # 필름을 입힌 가구인가: 겉(문) 색이 필름 재질이면 업체가 새로 짠 가구가 아니라 있던 가구에 필름을 바르는 것 → 가구 쪽을 만들지 않고, 장면의 마감재(필름)에 적는다
    def self.film_furn?(fu)
      d = fu[:door]
      d && other_finish?(d[0]) ? true : false
    end

    # 가구 마감재가 아닌 다른 마감재(필름 · 도배 · 페인트 · 타일)인가 — 이름이 "가구"로 시작하는 재질은 가구 마감재다
    def self.other_finish?(name)
      n = name.to_s.strip
      !n.start_with?('가구') && %w[필름 도배 페인트 타일].include?(DabinProposal.finish(n)[0].to_s)
    end

    def self.mat_info(m)
      return nil unless m
      nm = m.display_name.to_s
      return nil if DabinProposal.no_name_mat?(nm)          # 이름 없는 재질은 적지 않는다
      nm = "#{nm.sub(/\A다빈_(가구|냉장고장)_/, '')} (기본색 · 마감재 미지정)" if nm.start_with?('다빈_가구_', '다빈_냉장고장_')
      c = m.color
      [nm, [c.red, c.green, c.blue]]
    end

    # 묶음 안에서 이름이 pat 에 맞는 부재(판)를 찾아 그 재질을 돌려준다. 부재에 칠이 없으면 바깥 묶음의 칠을 따른다
    def self.part_mat(ents, pat, inherit, depth = 0)
      ents.grep(Sketchup::Group).each do |g|
        own = g.material || inherit
        if g.name.to_s =~ pat
          f = g.entities.grep(Sketchup::Face).max_by { |x| x.area }
          m = (f && f.material) || own
          return m if m
        end
        if depth < 3 && (g.get_attribute('DabinFurniture', 'kind') || g.get_attribute('DabinFurniture', 'leg'))
          m = part_mat(g.entities, pat, own, depth + 1)
          return m if m
        end
      end
      nil
    end

    # 가구 안에 들어간 것: 판(문·통…)이 아닌 물건들 → [[구분, 이름, 모델 좌표, 열쇠], …]
    def self.furn_items(ents, tr, faucets, out = [], depth = 0)
      ents.each do |e|
        next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
        next if e.hidden?
        wt = tr * e.transformation
        if e.get_attribute('DabinFurniture', 'kind') || e.get_attribute('DabinFurniture', 'leg')
          faucets << (JSON.parse(e.get_attribute('DabinFurniture', 'cfg', '{}').to_s)['faucet'].to_s rescue '')
          furn_items(e.definition.entities, wt, faucets, out, depth + 1) if depth < 3
          next
        end
        next if e.name.to_s =~ /\(우드\)/          # 우드 칸 묶음은 가구의 판이다 ("들어가는 것"이 아니라 마감 표에 색으로 적는다)
        inner = e.definition.entities
        plain = e.is_a?(Sketchup::Group) && inner.none? { |x| x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance) } && inner.grep(Sketchup::Face).size <= 12
        next if plain
        nm = e.name.to_s.strip
        nm = e.definition.name.to_s.strip if nm.empty? || nm =~ NO_NAME
        item = e.get_attribute('DabinAppliance', 'item').to_s
        next if item == 'robo'
        type = if item == 'dish' then '식기세척기'
               elsif item == 'cooktop' then '인덕션'
               elsif item == 'robo_station' then '로봇청소기'
               elsif nm =~ /싱크볼/ || e.definition.get_attribute('DabinFurniture', 'sink') then '싱크볼'
               elsif nm =~ /수전/ || faucets.include?(nm) || e.get_attribute('DabinLight', 'item').to_s == 'faucet' || e.definition.get_attribute('DabinLight', 'item').to_s == 'faucet' then '수전'
               elsif nm =~ /콘센트/ then '콘센트'
               elsif nm =~ /후드|하츠/ then '후드'
               elsif nm =~ NO_NAME || nm.empty? then nil
               else '기타'
               end
        next unless type
        if %w[콘센트 후드 기타].include?(type)          # 이름으로만 알아본 것은 소스 보관함에 있는 소스일 때만 적는다
          src = (e.get_attribute('DabinLibrary', 'src') || e.definition.get_attribute('DabinLibrary', 'src')).to_s
          next unless !src.empty? || lib_names.include?(nm.unicode_normalize(:nfc)) || lib_names.include?(e.definition.name.to_s.strip.unicode_normalize(:nfc))
        end
        lsrc = (e.get_attribute('DabinLibrary', 'src') || e.definition.get_attribute('DabinLibrary', 'src')).to_s
        inlib = !lsrc.empty? || lib_names.include?(nm.unicode_normalize(:nfc)) || lib_names.include?(e.definition.name.to_s.sub(/\s*#\d+\z/, '').strip.unicode_normalize(:nfc))
        out << [type, (nm =~ NO_NAME ? '' : nm), tr * e.bounds.center, "#{type}|#{out.count { |x| x[0] == type } + 1}", tr, e, tr * e.transformation, inlib]
      end
      out
    end

    # 가구의 특이사항: 말로는 알기 어려운 곳을 "위에서 본 자리(주황) + 보는 방향 화살표 + 그 방향에서 본 모습 + 한 줄 설명"으로 보여 주려고 모은다
    #   코너(멍장)를 거실 쪽에서 쓰는 장 · 뒤쪽(거실 쪽) 수납 · 뒤쪽 의자 자리 · 식기세척기 · 로봇청소기장
    #   → [{ desc:, pts: [바닥 네 귀(모델 좌표)], c: 가운데, dir: 카메라가 보는 방향, w: 폭, h: 높이 }]
    def self.furn_specials(e, wt, items)
      out = []
      legs = []
      k = e.get_attribute('DabinFurniture', 'kind').to_s
      if k == 'set'
        e.definition.entities.grep(Sketchup::Group).each { |g| legs << [g, wt * g.transformation] if g.get_attribute('DabinFurniture', 'leg') || %w[lower island].include?(g.get_attribute('DabinFurniture', 'kind').to_s) }
      elsif %w[lower island].include?(k)
        legs << [e, wt]
      end
      legs.each do |g, ft|
        cfg = (JSON.parse(g.get_attribute('DabinFurniture', 'cfg', '{}').to_s) rescue {})
        rear = cfg['rear'].is_a?(Hash) ? cfg['rear'] : (cfg['isl'].is_a?(Hash) ? cfg['isl'] : {})
        all = Geom::BoundingBox.new; corner = Geom::BoundingBox.new; back = Geom::BoundingBox.new
        g.definition.entities.grep(Sketchup::Group).each do |pg|
          next if pg.get_attribute('DabinFurniture', 'kind') || pg.hidden?
          all.add(pg.bounds)
          nm = pg.name.to_s
          if nm =~ /\A코너 / && nm !~ /EP/ then corner.add(pg.bounds)
          elsif nm =~ /\A뒤 / then back.add(pg.bounds)
          end
        end
        next if all.empty?
        ly = ft.yaxis; ly = Geom::Vector3d.new(ly.x, ly.y, 0)
        next if ly.length.to_f < 1.0e-6
        ly.normalize!
        mk = lambda do |bb, desc, from_rear|
          lo = bb.min; hi = bb.max
          pts = [[lo.x, lo.y], [hi.x, lo.y], [hi.x, hi.y], [lo.x, hi.y]].map { |x, y| ft * Geom::Point3d.new(x, y, lo.z) }
          out << { desc: desc, pts: pts, c: ft * Geom::Point3d.new((lo.x + hi.x) / 2.0, (lo.y + hi.y) / 2.0, (lo.z + hi.z) / 2.0),
                   dir: (from_rear ? ly.reverse : ly), w: (hi.x - lo.x).to_f, h: (hi.z - lo.z).to_f, dep: (hi.y - lo.y).to_f }
        end
        unless corner.empty?
          mk.call(corner, "코너(멍장)를 거실 쪽에서 쓰는 #{rear['cz'].to_s == 'robo' ? '로봇청소기장' : '문장'} · 폭 #{((corner.max.x - corner.min.x) / MM).round}", true)
        end
        mk.call(back, "거실 쪽(뒤) 수납장 · 폭 #{((back.max.x - back.min.x) / MM).round}", true) unless back.empty?
        if rear['seat'].to_s == 'back'          # 뒤쪽 의자 자리: 뒤쪽에서 장이 없는 구간
          used = Geom::BoundingBox.new; used.add(corner) unless corner.empty?; used.add(back) unless back.empty?
          a0 = all.min.x; a1 = all.max.x
          l, r = used.empty? ? [a0, a1] : ((used.min.x - a0) >= (a1 - used.max.x) ? [a0, used.min.x] : [used.max.x, a1])
          if (r - l) > 300.0 * MM
            sb = Geom::BoundingBox.new
            sb.add(Geom::Point3d.new(l, all.max.y - 320.0 * MM, all.min.z)); sb.add(Geom::Point3d.new(r, all.max.y, all.max.z))
            mk.call(sb, "의자 자리 · 폭 #{((r - l) / MM).round} (상판 밑이 비어 있어 무릎이 들어갑니다)", true)
          end
        end
      end
      items.each do |type, _nm, pos, _key, tr|
        next unless %w[식기세척기 로봇청소기].include?(type) && tr
        lx = tr.xaxis; ly = tr.yaxis
        lx = Geom::Vector3d.new(lx.x, lx.y, 0); ly = Geom::Vector3d.new(ly.x, ly.y, 0)
        next if lx.length.to_f < 1.0e-6 || ly.length.to_f < 1.0e-6
        lx.normalize!; ly.normalize!
        # 보는 방향은 그 가전이 들어 있는 장(다리)의 앞→뒤 방향을 쓴다 (가전 묶음 자체의 방향을 쓰면 장을 옆에서 본 사진이 찍힐 수 있다)
        own = legs.find do |g, ft|
          begin
            l = ft.inverse * pos
            bb = g.definition.bounds
            tol = 80.0 * MM
            l.x >= bb.min.x - tol && l.x <= bb.max.x + tol && l.y >= bb.min.y - tol && l.y <= bb.max.y + tol
          rescue StandardError
            false
          end
        end
        # 다리별 기록(legs)이 있는 장은 그 기록의 방향이 진짜 앞뒤다 (가구 사진을 찍을 때 쓰는 것과 같은 기준)
        la = (JSON.parse(e.get_attribute('DabinFurniture', 'legs').to_s) rescue nil)
        cand = (la.is_a?(Array) ? la : []).map do |lg|
          next nil unless lg.is_a?(Hash) && lg['t'].is_a?(Array) && lg['t'].size == 16
          tw = wt * Geom::Transformation.new(lg['t'])
          l = (tw.inverse * pos rescue nil)
          next nil unless l
          len = lg['dim'].is_a?(Array) ? lg['dim'][0].to_f * MM : nil
          [tw, l, len]
        end.compact
        unless cand.empty?
          inside = cand.select { |_tw, l, len| len && len > 0 && l.x >= -100.0 * MM && l.x <= len + 100.0 * MM }
          pick = (inside.empty? ? cand : inside).min_by { |_tw, l, _len| l.y.to_f.abs }
          own = [nil, pick[0]]
        end
        if own
          fy = own[1].yaxis; fy = Geom::Vector3d.new(fy.x, fy.y, 0)
          if fy.length.to_f > 1.0e-6
            fy.normalize!
            ly = fy
            lx = ly * Z_AXIS; lx.normalize!
          end
        end
        hw = 320.0 * MM
        b = Geom::Point3d.new(pos.x, pos.y, pos.z - 420.0 * MM)
        pts = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map { |i, j| Geom::Point3d.new(b.x + (lx.x * i + ly.x * j) * hw, b.y + (lx.y * i + ly.y * j) * hw, b.z) }
        out << { desc: "#{type == '로봇청소기' ? '로봇청소기장' : type} 자리", pts: pts, c: pos, dir: ly, w: hw * 2, h: 860.0 * MM, dep: hw * 2 }
      end
      out.first(4)
    rescue StandardError => er
      DabinProposal.log("가구 특이사항 오류: #{er.class}: #{er.message}")
      []
    end

    # 이름으로 알아본 가구는 어디가 앞인지 적혀 있지 않다 → 문이 달린 쪽이 앞.
    #   문 이름의 부재가 붙은 면, 없으면 선(문 틈·손잡이)이 더 많은 면. 그래도 모르겠으면 벽에 붙은 쪽이 뒤. → 벽 쪽(뒤)을 가리키는 방향
    def self.back_dir(model, e, wt)
      b = e.definition.bounds
      sx = (b.max.x - b.min.x).to_f; sy = (b.max.y - b.min.y).to_f; sz = (b.max.z - b.min.z).to_f
      ax = sx <= sy ? X_AXIS : Y_AXIS          # 깊이 방향 = 바닥에서 본 가로·세로 중 짧은 쪽
      half = [sx, sy].min / 2.0
      c = b.center
      free = [1, -1].map do |sg|
        tot = 0.0
        [0.3, 0.5, 0.7].each do |hz|          # 높이를 달리해 세 번 (낮은 물건에 한 번 걸려도 괜찮게)
          o = wt * Geom::Point3d.new(c.x + ax.x * (half + 25.0 * MM) * sg, c.y + ax.y * (half + 25.0 * MM) * sg, b.min.z + sz * hz)
          d = (wt * Geom::Point3d.new(c.x + ax.x * (half + 1000.0) * sg, c.y + ax.y * (half + 1000.0) * sg, b.min.z + sz * hz)) - o
          hit = model.raytest([o, d], true)
          tot += hit ? [o.distance(hit[0]).to_f, 6000.0 * MM].min : 6000.0 * MM
        end
        tot
      end
      front = free[0] >= free[1] ? 1 : -1
      # 문이 달린 쪽이 앞: ① 이름이 문·도어·서랍인 부재가 어느 면에 붙어 있나 ② 없으면, 선(문 사이 틈·손잡이)이 더 많은 면
      ai = ax == X_AXIS ? 0 : 1
      lo = (ai.zero? ? b.min.x : b.min.y).to_f; hi = (ai.zero? ? b.max.x : b.max.y).to_f
      near = [30.0 * MM, (hi - lo) * 0.2].min
      named = [0.0, 0.0]; lines = [0.0, 0.0]; seen = 0
      scan = lambda do |ents, tr, depth|
        ents.each do |x|
          break if seen > 30_000
          if x.is_a?(Sketchup::Edge)
            seen += 1
            p1 = tr * x.start.position; p2 = tr * x.end.position
            a1 = p1.to_a[ai].to_f; a2 = p2.to_a[ai].to_f
            if (a1 - hi).abs < near && (a2 - hi).abs < near then lines[0] += p1.distance(p2).to_f
            elsif (a1 - lo).abs < near && (a2 - lo).abs < near then lines[1] += p1.distance(p2).to_f
            end
          elsif depth < 3 && (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) && !x.hidden?
            t2 = tr * x.transformation
            if [x.name.to_s, x.definition.name.to_s].any? { |t| t =~ /문|도어|서랍|door|drawer/i }
              bc = t2 * x.definition.bounds.center
              av = bc.to_a[ai].to_f
              named[(av - lo) > (hi - av) ? 0 : 1] += 1.0
            end
            scan.call(x.definition.entities, t2, depth + 1)
          end
        end
      end
      scan.call(e.definition.entities, Geom::Transformation.new, 0)
      if named[0] != named[1] then front = named[0] > named[1] ? 1 : -1
      elsif lines.max > 0 && lines.max > lines.min * 1.15 then front = lines[0] > lines[1] ? 1 : -1
      end
      v = (wt * Geom::Point3d.new(c.x - ax.x * front, c.y - ax.y * front, c.z)) - (wt * c)
      v = Geom::Vector3d.new(v.x, v.y, 0)
      v.length.to_f < 1.0e-9 ? nil : v.normalize
    rescue StandardError
      nil
    end

    # 모델 안의 가구 [{ e:, wt:, pid:, kind:, name:, door:, top:, items:, specials:, back: 벽 쪽 방향(이름으로 알아본 가구만) }]
    # 재사용 가구인가: 그룹(인스턴스)·정의·태그 이름에 "재사용" 이 들어 있는 가구
    # 앞뒤 양쪽을 다 보여 줘야 하는 가구인가: 뒤쪽에도 문이나 장이 있을 때만 (뒤 수납장 · 코너 장). 뒤가 백판·의자 자리뿐이면 한 장
    # 하부장 안에 코너(멍장)의 거실 쪽 장이 실제로 만들어져 있는가 (그 장의 부재 이름은 '코너 …' 로 시작한다. 코너 채움목·EP·마감판은 보통 코너에도 있어서 뺀다)
    def self.corner_rear?(e)
      found = false
      look = lambda do |ents, depth|
        ents.each do |x|
          next unless x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)
          nm = x.name.to_s
          if nm.start_with?('코너 ') && nm !~ /채움목|EP|마감판/
            found = true
            return
          end
          look.call(x.definition.entities, depth + 1) if depth < 2 && !found
        end
      end
      look.call(e.definition.entities, 0)
      found
    rescue StandardError
      false
    end

    def self.furn_both?(e)
      cfgs = [e.get_attribute('DabinFurniture', 'cfg').to_s] + ((JSON.parse(e.get_attribute('DabinFurniture', 'legs').to_s) rescue []) || []).map { |lg| lg['cfg'].to_s }
      cfgs.any? do |c|
        h = (JSON.parse(c) rescue nil)
        next false unless h.is_a?(Hash)
        [h['rear'], h['isl']].any? do |r|
          next false unless r.is_a?(Hash)
          next true if r['seat'].to_s == 'door'
          # 코너(멍장) 거실 쪽 장: 설정에 켜져 있어도 멍장 코너가 없으면 실제로는 안 만들어진다 → 그 장의 부재가 정말 있을 때만 뒤에서도 보여 준다
          next true if %w[door robo].include?(r['cz'].to_s) && corner_rear?(e)
          r['seat'].to_s == 'back' && !r['rw'].nil? && r['rw'].to_f >= 0.0      # rw: -1 = 전부 의자 자리 · 0 = 전부 수납 · 그 사이 = 의자 + 수납
        end
      end
    rescue StandardError
      false
    end

    # 뒤쪽(거실 쪽)에서 쓰는 자리들: 위에서 본 그림에 빗금으로 표시한다 → [[모델 좌표 꼭짓점 4개], …]
    #   · 뒤쪽 사용(의자 자리 · 뒤 수납장): 그 다리의 뒤쪽 깊이만큼의 띠   · 코너(멍장) 거실 쪽 장: 그 장 부재들이 차지한 자리
    def self.rear_zones(e, wt)
      out = []
      strip = lambda do |tw, dim, r|
        next unless r.is_a?(Hash) && dim.is_a?(Array) && dim.size == 3
        dep = r['seat'].to_s == 'back' ? r['sd'].to_f : (r['seat'].to_s == 'door' ? (r['bd'] || 300.0).to_f : 0.0)
        next if dep < 100.0
        w = dim[0].to_f; z = dim[1].to_f
        out << [[0.0, 0.0], [w, 0.0], [w, -dep], [0.0, -dep]].map { |x, y| tw * Geom::Point3d.new(x * MM, y * MM, z * MM) }
      end
      legs = (JSON.parse(e.get_attribute('DabinFurniture', 'legs').to_s) rescue nil)
      if legs.is_a?(Array) && !legs.empty?
        legs.each do |lg|
          next if lg['pend'] || !lg['t'].is_a?(Array) || lg['t'].size != 16
          h = (JSON.parse(lg['cfg'].to_s) rescue {})
          tw = wt * Geom::Transformation.new(lg['t'])
          strip.call(tw, lg['dim'], h['rear']); strip.call(tw, lg['dim'], h['isl'])
        end
      else
        h = (JSON.parse(e.get_attribute('DabinFurniture', 'cfg').to_s) rescue {})
        dim = e.get_attribute('DabinFurniture', 'dim')
        strip.call(wt, dim, h['rear']); strip.call(wt, dim, h['isl'])
      end
      # 코너(멍장) 거실 쪽 장: 이름이 '코너 1번 …' · '코너 장 …' 인 부재들 (코너 EP · 코너 채움목은 아니다)
      bxs = e.definition.entities.grep(Sketchup::Group).select { |g| g.name.to_s =~ /\A코너 (\d|장 )/ }.map do |g|
        bb = Geom::BoundingBox.new
        gb = g.bounds
        (0..7).each { |i| bb.add(gb.corner(i).transform(wt)) }
        bb
      end
      pad = 60.0 * MM
      until bxs.empty?                             # 붙어 있는 것끼리 한 자리로
        cur = bxs.shift
        loop do
          hit = bxs.find { |b| cur.min.x <= b.max.x + pad && b.min.x <= cur.max.x + pad && cur.min.y <= b.max.y + pad && b.min.y <= cur.max.y + pad }
          break unless hit
          cur.add(hit); bxs.delete(hit)
        end
        z = cur.max.z
        out << [[cur.min.x, cur.min.y], [cur.max.x, cur.min.y], [cur.max.x, cur.max.y], [cur.min.x, cur.max.y]].map { |x, y| Geom::Point3d.new(x, y, z) }
      end
      out
    rescue StandardError
      []
    end

    TOP_PART = /\A상판|(?:\A|\s)상판\z/ unless const_defined?(:TOP_PART)          # 상판 부재 이름: '상판' · '1통 화장대 상판' (… 상판 서랍 은 아니다)

    # 가구 겉에 보이는 두 번째·세 번째 색: 가구에 칠한 색(main) 말고, 부재에 따로 칠해 둔 색을 넓이 순으로 (홈바 우드 칸 · 신발장 오픈장 등)
    #   루비가 넣은 기본색·제품 색(이름이 '다빈'으로 시작)과 비치는 재질(유리)은 뺀다 → [[이름, [r, g, b]], …] 최대 2개
    def self.extra_mats(e, main)
      area = Hash.new(0.0)
      grab = lambda do |ents, inherit, depth|
        ents.each do |x|
          if x.is_a?(Sketchup::Face)
            m = x.material || inherit
            area[m] += x.area if m
          elsif depth < 3 && (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) && !x.hidden?
            # 가전·수전·콘센트 같은 제품과 상판은 따로 적는다. 제품인지는 넣을 때 붙은 표(다빈 루비의 표)로만 본다 —
            #   이름으로 보면 '1통 화장대 상판' · '오픈장 바닥판' 같은 가구 부재가 이름 속 낱말(화장대 · 오픈장) 때문에 다른 가구로 잡혀 색이 빠진다
            next if x.name.to_s =~ TOP_PART || ([x, x.definition].any? { |y| y.attribute_dictionaries } && product(x))
            grab.call(x.definition.entities, x.material || inherit, depth + 1)
          end
        end
      end
      grab.call(e.definition.entities, nil, 0)
      area.reject { |m, a| m == main || m.display_name.to_s =~ /IB60_|R4_|TA253/ || !m.valid? || m.display_name.to_s.start_with?('다빈') || (m.respond_to?(:alpha) && m.alpha.to_f < 0.99) || a < 60.0 }      # 60 제곱인치(약 0.04㎡)보다 작은 것은 철물 같은 자잘한 것
          .sort_by { |_, a| -a }.first(2).map { |m, _| mat_info(m) }
    rescue StandardError
      []
    end

    # 우드 칸(홈바 칸 · 유리장 안 등)의 색: 칠해 둔 색, 아직 안 칠했으면 '마감재 미지정'. 우드 칸이 없는 가구는 nil
    def self.niche_mat(e)
      gs = e.definition.entities.grep(Sketchup::Group).select { |g| g.name.to_s =~ /\(우드\)/ }
      if gs.empty?          # 신발장 · 붙박이장의 오픈장: 오픈장 판에 따로 칠해 둔 색 (안 칠했으면 문 색 그대로라 적지 않는다)
        e.definition.entities.grep(Sketchup::Group).select { |g| g.name.to_s =~ /오픈장/ }.each do |g|
          f = g.entities.grep(Sketchup::Face).max_by { |x| x.area }
          m = (f && f.material) || g.material
          next if m.nil? || m == e.material || m.display_name.to_s.start_with?('다빈')
          return mat_info(m)
        end
        return nil
      end
      gs.each do |g|
        m = g.material || part_mat(g.entities, /./, nil)
        f = g.entities.grep(Sketchup::Face).max_by { |x| x.area }
        m ||= f.material if f
        return mat_info(m) if m
      end
      ['마감재 미지정', [236, 236, 236]]
    rescue StandardError
      nil
    end

    # 하부장 세트의 상판은 세트 밖에 따로 놓인 객체다 ('of' = 세트의 표). 그 상판 객체를 찾는다 (같은 묶음 안에서)
    def self.set_top(e)
      sid = e.get_attribute('DabinFurniture', 'sid')
      return nil unless sid
      # 세트를 복사해 두면 같은 표의 상판이 여러 개다 → 이 세트 바로 위에 얹힌 것(가장 가까운 것)만 고른다
      c = e.bounds.center
      tg = e.parent.entities.grep(Sketchup::Group).select { |g| g.valid? && !g.hidden? && g.get_attribute('DabinFurniture', 'kind') == 'top' && g.get_attribute('DabinFurniture', 'of') == sid }
            .min_by { |g| q = g.bounds.center; Math.hypot(q.x - c.x, q.y - c.y) }
      return nil unless tg
      q = tg.bounds.center
      Math.hypot(q.x - c.x, q.y - c.y) < 300.0 * MM ? tg : nil
    rescue StandardError
      nil
    end

    def self.set_top_mat(e)
      tg = set_top(e)
      return nil unless tg
      f = tg.entities.grep(Sketchup::Face).max_by { |x| x.area }
      (f && f.material) || tg.material || part_mat(tg.entities, /상판/, tg.material)
    rescue StandardError
      nil
    end

    # 재사용 표시는 하나로 정했다: 이름이 "재사용"인 재질(재사용1 …)을 입힌 것. (이름·태그에 재사용이라고 쓴 것은 보지 않는다)
    def self.furn_reuse?(e)
      reuse_painted?(e)
    rescue StandardError
      false
    end

    def self.reuse_mat?(m)
      m && m.valid? && reuse_word?(m.display_name)
    end

    # 재사용 재질을 입힌 물건인가: 묶음에 입혔거나, 그 안의 면·부재에 바로 입혔거나
    def self.reuse_painted?(e)
      return true if reuse_mat?(e.material)
      e.definition.entities.any? { |x| x.respond_to?(:material) && reuse_mat?(x.material) }
    rescue StandardError
      false
    end

    # 재사용 가구들의 평면도 위 자리: [{ no:, name:, size:, x:, y:, poly: [[x, y] × 4] }, …]  (geo = 평면도 카메라 정보)
    def self.reuse_marks(list, geo, model = nil)
      ctr, right, upv, gw, gh = geo
      fxy = lambda { |q| v = q - ctr; [((v % right) / gw + 0.5).round(4), (0.5 - (v % upv) / gh).round(4)] }
      out = list.each_with_index.map do |fu, i|
        b = fu[:e].definition.bounds
        cs = [[b.min.x, b.min.y], [b.max.x, b.min.y], [b.max.x, b.max.y], [b.min.x, b.max.y]].map { |x, y| Geom::Point3d.new(x, y, b.min.z).transform(fu[:wt]) }
        poly = cs.map { |q| fxy.call(q) }
        dims = [(b.max.x - b.min.x).to_f, (b.max.y - b.min.y).to_f].map { |v| (v / MM).round }.sort.reverse + [((b.max.z - b.min.z).to_f / MM).round]
        nm = fu[:name].to_s.gsub('재사용', '').gsub(/[_\-()\[\]·]+/, ' ').strip
        nm = fu[:kind].to_s if nm.empty? || nm == '가구'
        nm = '가구' if nm.empty?
        { 'no' => i + 1, 'name' => nm, 'size' => '기존 그대로',
          'x' => (poly.sum { |q| q[0] } / 4.0).round(4), 'y' => (poly.sum { |q| q[1] } / 4.0).round(4), 'poly' => poly }
      end
      return out unless model
      # 가구가 아닌 재사용 항목(재사용 재질을 입힌 문·물건·면): 표에 한 줄씩 적고, 번호를 이어서 매겨 평면도의 그 자리에도 같은 번호를 찍는다 (같은 것은 한 줄 — 자리마다 같은 번호)
      seen = list.map { |fu| fu[:e] }
      extra = Hash.new(0)
      epts = Hash.new { |hh, k| hh[k] = [] }
      surfs = Hash.new { |hh, k| hh[k] = [] }          # 면(바닥·벽·천장)마다 [넓이, 가운데 자리]
      ident = Geom::Transformation.new
      surf_of = lambda { |f, wt| n = f.normal.transform(wt); n.length.to_f < 1.0e-9 ? '벽' : ((z = n.z.to_f / n.length.to_f) > 0.5 ? '바닥' : (z < -0.5 ? '천장' : '벽')) }
      model.entities.grep(Sketchup::Face).each { |f| surfs[surf_of.call(f, ident)] << [f.area.to_f, f.bounds.center] if reuse_mat?(f.material) }
      skips = (model ? skip_faces(model) : []).map { |pts, _| c = pts.inject(Geom::Vector3d.new(0, 0, 0)) { |a, q| a + Geom::Vector3d.new(q.x, q.y, q.z) }; Geom::Point3d.new(c.x / pts.size, c.y / pts.size, c.z / pts.size) }
      walk(model.entities, ident, 0) do |e, wt|
        next :stop if e.get_attribute('DabinFurniture', 'kind') || e.get_attribute('DabinAppliance', 'item') == 'fridge_cab' || seen.include?(e)
        next unless reuse_painted?(e)
        b = e.definition.bounds
        big = [b.width.to_f, b.depth.to_f, b.height.to_f].max / MM
        nm = [e.name.to_s, e.definition.name.to_s].map { |t| t.gsub('재사용', '').gsub(/[_\-()\[\]·]+/, ' ').sub(/\s*#\d+\z/, '').strip }.find { |t| !t.empty? && t !~ NO_NAME }
        pr = product(e)
        nm ||= pr[0].to_s if pr && !pr[0].to_s.empty?
        plain = nm.to_s =~ /\A(바닥|벽|벽체|천장|천정|floor|wall|ceiling)[\s_\-\d]*\z/i      # 이름이 그냥 '바닥'·'벽'인 묶음은 물건이 아니라 면으로 적는다
        if !plain && (nm || big <= 4000.0)          # 물건(문·장·기구 등): 이름으로 한 줄
          # 이름 없는 묶음: 무엇인지 알 수 있으면 그 이름으로 적는다 ('기존 그대로'만 두 번 적히지 않게) — 목공 벽은 '가벽', 얇고 높은 것은 '벽'
          unless nm
            thin = [b.width.to_f, b.depth.to_f].min / MM
            nm = if e.attribute_dictionary('DabinWoodwork') || (e.layer && e.layer.name.to_s == '목공') then '가벽'
                 elsif thin <= 400.0 && b.height.to_f / MM >= 1500.0 then '벽'
                 end
          end
          key = nm || '기존 그대로'
          extra[key] += 1
          epts[key] << (wt * b.center)
        else                                       # 방 전체를 묶어 둔 큰 묶음: 칠한 면(바닥·벽·천장)으로 적는다
          e.definition.entities.grep(Sketchup::Face).each { |f| surfs[surf_of.call(f, wt)] << [f.area.to_f, wt * f.bounds.center] if reuse_mat?(f.material) || (f.material.nil? && reuse_mat?(e.material)) }
          next
        end
        :stop
      end
      no = out.size
      add = lambda do |nm, size, pts|
        no += 1
        ps = pts.map { |q| fxy.call(q) }.select { |x, y| x >= 0.0 && x <= 1.0 && y >= 0.0 && y <= 1.0 }.first(12)
        out << { 'no' => no, 'name' => nm, 'size' => size, 'x' => (ps[0] ? ps[0][0] : nil), 'y' => (ps[0] ? ps[0][1] : nil), 'pts' => ps, 'poly' => [] }
      end
      extra.each { |nm, n| add.call(nm, (n > 1 ? "기존 그대로 · #{n}곳" : '기존 그대로'), epts[nm]) }
      %w[바닥 벽 천장].each do |sf|
        next if surfs[sf].empty?
        add.call("기존 #{sf} 그대로", '기존 그대로', surfs[sf].sort_by { |a, _| -a }.first(8).map { |_, c| c })          # 넓은 면부터 8곳까지 번호를 찍는다
      end
      unless skips.empty?                          # 미시공 구역: 한 줄, 자리마다 같은 번호 (주황색)
        add.call('미시공 구역', (skips.size > 1 ? "시공하지 않음 · #{skips.size}곳" : '시공하지 않음'), skips)
        out.last['skip'] = true
      end
      out
    rescue StandardError => e
      DabinProposal.log("재사용 가구 자리 오류: #{e.class}: #{e.message}")
      []
    end

    # 중문의 유리 종류: 중문 루비가 입힌 유리 재질('DB 브론즈유리' · 'DB 한지유리 화이트' …)을 찾아 [이름, [r, g, b]] 로. 유리가 없으면(통판) nil
    def self.jungmun_glass(e)
      found = nil
      look = lambda do |ents, depth|
        ents.each do |x|
          break if found
          m = x.respond_to?(:material) ? x.material : nil
          if m && m.display_name.to_s =~ /\ADB .*유리/
            found = m
          elsif depth < 4 && (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance))
            look.call(x.definition.entities, depth + 1)
          end
        end
      end
      look.call(e.definition.entities, 0)
      return nil unless found
      c = found.color
      [found.display_name.to_s.sub(/\ADB\s*/, ''), [c.red, c.green, c.blue]]
    rescue StandardError
      nil
    end

    # 중문의 유리를 크게 보여 줄 자리: 유리 한 장의 한가운데 구역(한 변 600 까지)을 모델 좌표의 상자로. 유리가 없으면 nil
    def self.glass_box(fu)
      hit = nil
      look = lambda do |ents, tr, depth|
        ents.each do |x|
          break if hit
          next unless x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)
          t = tr * x.transformation
          m = x.material
          if x.name.to_s =~ /유리/ || (m && m.display_name.to_s =~ /\ADB .*유리/)
            hit = [x, t]
          elsif depth < 4
            look.call(x.definition.entities, t, depth + 1)
          end
        end
      end
      look.call(fu[:e].definition.entities, fu[:wt], 0)
      return nil unless hit
      b = hit[0].definition.bounds
      bb = Geom::BoundingBox.new
      (0..7).each { |i| bb.add(hit[1] * b.corner(i)) }
      c = bb.center
      h = [[bb.width.to_f, bb.height.to_f, bb.depth.to_f].sort[1], 600.0 * MM].min / 2.0          # 가운데 치수 = 유리 폭
      crop = Geom::BoundingBox.new
      [-h, h].each { |dx| [-h, h].each { |dy| [-h, h].each { |dz| crop.add(Geom::Point3d.new(c.x + dx, c.y + dy, c.z + dz)) } } }
      crop
    rescue StandardError
      nil
    end

    # ------------------------------------------------------------------
    # 목공: 아치게이트 루비의 아치게이트 · 목공 루비의 TV 반매립 벽 · 단열 표시
    #   → [{ kind: 'arch' / 'tv' / 'insul', e:, wt:, pid:, name:, size:, note:, fin: }, ...] (아치게이트 · 반매립이 먼저, 단열이 뒤)
    # ------------------------------------------------------------------
    # 목공 쪽의 색상 칸: 도배 마감이면 "도배 마감" 이라고만 적고, 필름 등 나머지는 그 색 이름과 색 → "글" 또는 [이름, [r, g, b]] 또는 nil
    def self.wood_fin(m)
      mi = mat_info(m)
      return nil unless mi
      nm = m.display_name.to_s
      return nil if %w[다빈_걸레받이 다빈_몰딩 다빈_가구_문 다빈_가구_EP 다빈_가구_몰딩].include?(nm)          # 루비의 기본색(아직 마감을 정하지 않은 것)은 적지 않는다
      mi = [nm.sub(/\A다빈_(가구|냉장고장)_/, '').sub(/\A다빈_/, ''), mi[1]] if nm.start_with?('다빈_')          # 루비에 들어 있는 색(한솔 페즈크림 등)은 그 이름 그대로
      DabinProposal.finish(m.display_name.to_s)[0] == '도배' ? '도배 마감' : mi
    end

    # 묶음 안에서 가장 넓게 칠해진 재질 (묶음 자체에 칠한 색이 없을 때)
    def self.wide_mat(e)
      return e.material if e.material
      area = Hash.new(0.0)
      grab = lambda do |ents, depth|
        ents.each do |x|
          if x.is_a?(Sketchup::Face) then area[x.material] += x.area.to_f if x.material
          elsif depth < 3 && (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) then x.material ? (area[x.material] += 1.0) : grab.call(x.definition.entities, depth + 1)
          end
        end
      end
      grab.call(e.definition.entities, 0)
      area.max_by { |_m, a| a }&.first
    end

    # 우물천장: 목공 루비의 [우물천장] 버튼으로 넣은 것만 (우물천장 루비가 모델에 적어 둔 기록). 우물천장 버튼으로 직접 넣은 것은 목공 쪽에 넣지 않는다
    def self.wells(model, rims)
      out = []
      recs = begin
        JSON.parse(model.get_attribute('DabinWell', 'wells', '[]').to_s)
      rescue StandardError
        []
      end
      (recs.is_a?(Array) ? recs : []).each_with_index do |r, i|
        next unless r.is_a?(Hash) && r['wood']
        c = Geom::Point3d.new(r['x'].to_f * MM, r['y'].to_f * MM, r['z'].to_f * MM)
        d = [r['d'].to_f, 20.0].max * MM
        # 아직 그 자리에 있는가: 입구에서 위로 쏘면 깊이만큼 위의 올린 천장에 닿아야 한다 (가운데에 실링팬·조명이 달려 있을 수 있어 몇 군데에서 본다)
        hit = [[0, 0], [0.3, 0.3], [-0.3, 0.3], [0.3, -0.3], [-0.3, -0.3]].map do |fx, fy|
          st = Geom::Point3d.new(c.x + fx * r['w'].to_f * MM, c.y + fy * r['l'].to_f * MM, c.z - 20.0 * MM)
          h = model.raytest([st, Z_AXIS], false)
          h && (h[0].z - c.z - d).abs < [d * 0.5, 60.0 * MM].max ? h : nil
        end.compact.first
        next unless hit
        rim = rims.find { |q| Math.hypot(q[:c].x - c.x, q[:c].y - c.y) < 150.0 * MM && (q[:c].z - c.z).abs < 400.0 * MM }
        capm = hit[1].last.respond_to?(:material) ? hit[1].last.material : nil
        # 색상 칸은 몰딩에 실제로 입힌 것을 따른다: 필름을 입혔으면 그 필름, 도배지를 입혔으면 '도배 마감'. 아직 아무것도 안 입혔으면 만들 때 고른 마감대로
        rf = rim ? wood_fin(rim[:mat]) : nil
        fins = if rf == '도배 마감'
                 [['우물천장', '도배 마감']]
               elsif rf
                 [['우물천장 (필름)', rf]]
               elsif r['finish'].to_s == 'film'
                 capf = wood_fin(capm)
                 capf = nil if capf == '도배 마감'          # 올린 천장의 도배를 필름 칸에 적지 않는다
                 [['우물천장 (필름)', capf || '필름 마감']]
               else
                 [['우물천장', '도배 마감']]
               end
        out << { kind: 'well', pid: "well#{i}", name: '우물천장', fins: fins, c: c, w: r['w'].to_f * MM, l: r['l'].to_f * MM, d: d }
      end
      out
    rescue StandardError => e
      DabinProposal.log("우물천장 읽기 오류: #{e.class}: #{e.message}")
      []
    end

    # 가벽을 묶지 않고 그냥 그려 둔 경우: 모델 맨 바깥의, 목공 태그에 있는 면들을 이어진 덩어리마다 한 항목으로
    def self.loose_walls(model)
      faces = model.entities.grep(Sketchup::Face).select { |f| !f.hidden? && f.layer.name.to_s == '목공' && f.layer.visible? }
      out = []
      until faces.empty? || out.size >= 12
        grp = faces.first.all_connected.grep(Sketchup::Face) & faces
        grp = [faces.first] if grp.empty?
        faces -= grp
        area = Hash.new(0.0)
        grp.each { |f| area[f.material] += f.area.to_f if f.material }
        m = area.max_by { |_k, a| a }&.first
        out << { kind: 'wall', faces: grp, pid: "wall#{out.size}_#{grp.first.persistent_id}", name: '가벽', fins: [['가벽', wood_fin(m)]] }
      end
      out
    rescue StandardError => e
      DabinProposal.log("가벽 읽기 오류: #{e.class}: #{e.message}")
      []
    end

    # 걸레받이 · 몰딩: 목공의 버튼으로 넣은 조각들을 종류마다 한 항목으로 (평면도에 구간 표시 + 색상). 색은 조각에 없으면 묶음의 색
    def self.wood_runs(model)
      acc = { 'base' => [[], []], 'mould' => [[], []] }          # 종류 => [바닥에 비친 네모들, 재질들]
      dig = lambda do |ents, tr, depth, inherit|
        ents.each do |e|
          next unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
          next if e.hidden? || !e.layer.visible?
          wt = tr * e.transformation
          mat = e.material || inherit
          k = e.get_attribute('DabinBaseboard', 'base') ? 'base' : (e.get_attribute('DabinBaseboard', 'mould') ? 'mould' : nil)
          if k
            next unless e.get_attribute('DabinBaseboard', 'wood')
            b = e.definition.bounds
            acc[k][0] << [[b.min.x, b.min.y], [b.max.x, b.min.y], [b.max.x, b.max.y], [b.min.x, b.max.y]].map { |x, y| Geom::Point3d.new(x, y, b.min.z).transform(wt) }
            acc[k][1] << mat
          elsif depth < 3
            dig.call(e.definition.entities, wt, depth + 1, mat)
          end
        end
      end
      dig.call(model.entities, Geom::Transformation.new, 0, nil)
      [['base', '걸레받이'], ['mould', '몰딩']].map do |k, nm|
        rects, mats = acc[k]
        next if rects.empty?
        fins = mats.uniq.map { |m| wood_fin(m) }.compact.uniq
        { kind: k, pid: "run_#{k}", name: nm, rects: rects, fins: (fins.empty? ? [[nm, nil]] : fins.map { |f| [nm, f] }) }
      end.compact
    rescue StandardError => e
      DabinProposal.log("걸레받이·몰딩 읽기 오류: #{e.class}: #{e.message}")
      []
    end

    def self.woodwork(model)
      out = []
      rims = []
      # 우물천장(필름 마감)의 테두리 몰딩: 천장 태그를 꺼 둔 채로도 찾는다 (작업할 때 천장을 꺼 두면 몰딩에 입힌 필름을 못 읽어서 '도배 마감'으로 나왔다)
      find_rims = lambda do |ents, tr, depth|
        ents.each do |e|
          next unless (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && !e.hidden?
          wt = tr * e.transformation
          if e.name.to_s == '등박스 몰딩'
            b = e.definition.bounds
            bb = Geom::BoundingBox.new
            (0..7).each { |i| bb.add(b.corner(i).transform(wt)) }
            rims << { c: bb.center, w: (bb.max.x - bb.min.x).to_f, l: (bb.max.y - bb.min.y).to_f, mat: wide_mat(e) }
          elsif depth < 3
            find_rims.call(e.definition.entities, wt, depth + 1)
          end
        end
      end
      find_rims.call(model.entities, Geom::Transformation.new, 0)
      walk(model.entities, Geom::Transformation.new, 0) do |e, wt|
        next :stop if e.name.to_s == '등박스 몰딩'
        if e.get_attribute('DabinArch', 'kind').to_s == 'trim'
          next :stop unless e.get_attribute('DabinArch', 'wood')          # 목공의 [아치게이트] 버튼으로 넣은 것만 목공 쪽에 넣는다
          m = e.name.to_s.match(/(\d+)\s*[×x]\s*(\d+)/)
          out << { kind: 'arch', e: e, wt: wt, pid: e.persistent_id, name: '아치게이트', fins: [['아치게이트 문선', wood_fin(wide_mat(e))]] }
          next :stop
        end
        wk = e.get_attribute('DabinWoodwork', 'kind').to_s
        if wk == 'tv_wall'
          pl = begin
            JSON.parse(e.get_attribute('DabinWoodwork', 'plan').to_s)
          rescue StandardError
            {}
          end
          b = e.definition.bounds
          dims = [(b.max.x - b.min.x).to_f, (b.max.y - b.min.y).to_f].map { |v| (v / MM).round }.max
          ww = pl['w'].to_f > 0 ? pl['w'].to_f.round : dims
          hh = pl['h'].to_f > 0 ? pl['h'].to_f.round : ((b.max.z - b.min.z).to_f / MM).round
          dn = e.name.to_s[/\(([^)]*)\)/, 1].to_s
          out << { kind: 'tv', e: e, wt: wt, pid: e.persistent_id, name: 'TV 반매립 벽', fins: [['TV 반매립 벽', wood_fin(wide_mat(e))]] }
          next :stop
        elsif wk == 'insul'
          w = e.get_attribute('DabinWoodwork', 'w').to_f; h = e.get_attribute('DabinWoodwork', 'h').to_f
          where = { 'ceil' => '천장', 'wall' => '벽면' }[e.get_attribute('DabinWoodwork', 'where').to_s] || ''          # (벽 위의 띠는 따로 적지 않는다 — 평면도의 번호만)
          it = { kind: 'insul', e: e, wt: wt, pid: e.persistent_id, name: '단열', note: where, fins: [] }
          fs = e.definition.entities.grep(Sketchup::Face)
          if fs.size > 1          # 창·문 자리를 건너뛴 단열: 조각마다 따로 그린다 (창 자리가 막혀 보이지 않게)
            it[:rects] = fs.map do |f|
              fb = f.bounds
              [[fb.min.x, fb.min.y], [fb.max.x, fb.min.y], [fb.max.x, fb.max.y], [fb.min.x, fb.max.y]].map { |x, y| Geom::Point3d.new(x, y, fb.min.z).transform(wt) }
            end
          end
          out << it
          next :stop
        end
        # 가벽: 목공의 [가벽]을 켜 두고 그린 것 (목공 태그에 있는 묶음, 또는 목공 태그의 면을 묶은 것)
        if wk == 'wall' || e.layer.name.to_s == '목공' || e.definition.entities.grep(Sketchup::Face).first(6).any? { |f| f.layer.name.to_s == '목공' }
          next :stop if (e.attribute_dictionaries || []).any? { |d| d.name.to_s.start_with?('Dabin') && d.name.to_s != 'DabinWoodwork' }
          out << { kind: 'wall', e: e, wt: wt, pid: e.persistent_id, name: '가벽', fins: [['가벽', wood_fin(wide_mat(e))]] }
          next :stop
        end
      end
      out.concat(wells(model, rims))
      out.concat(loose_walls(model))
      out.concat(wood_runs(model))
      rank = { 'insul' => 1, 'base' => 2, 'mould' => 3 }
      out.each_with_index.sort_by { |q, i| [rank[q[:kind]] || 0, i] }.map(&:first)
    rescue StandardError => e
      DabinProposal.log("목공 읽기 오류: #{e.class}: #{e.message}")
      []
    end

    # 정면에서 보려면 어디를 어느 쪽으로 봐야 하는지: { c: 가운데, n: 앞쪽(벽에서 수직), w: 폭, h: 높이, t: 두께 } (모두 모델 좌표)
    #   앞쪽 = 옆으로 선 면들의 방향 가운데, 그쪽으로 잰 두께가 가장 얇은 방향 (아치 문선도 반매립 벽도 폭보다 두께가 얇다)
    def self.wood_front(it)
      pts = []; nrm = []
      grab = lambda do |ents, tr, depth|
        ents.each do |x|
          if x.is_a?(Sketchup::Face)
            x.vertices.each { |v| pts << v.position.transform(tr) }
            n = x.normal.transform(tr)
            nrm << Geom::Vector3d.new(n.x, n.y, 0).normalize if n.length.to_f > 1.0e-9 && (n.z.to_f / n.length.to_f).abs < 0.05
          elsif depth < 3 && (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance))
            grab.call(x.definition.entities, tr * x.transformation, depth + 1)
          end
        end
      end
      it[:faces] ? grab.call(it[:faces].select(&:valid?), Geom::Transformation.new, 9) : grab.call(it[:e].definition.entities, it[:wt], 0)
      return nil if pts.size < 4 || nrm.empty?
      cand = []
      nrm.each { |n| cand << n unless cand.any? { |c| (c % n).abs > 0.999 } }
      ext = lambda { |d| vs = pts.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % d }; [vs.min, vs.max] }
      n = cand.min_by { |d| a, b = ext.call(d); b - a }
      u = n * Z_AXIS
      na, nb = ext.call(n); ua, ub = ext.call(u)
      zs = pts.map(&:z)
      nm = (na + nb) / 2.0; um = (ua + ub) / 2.0
      c = Geom::Point3d.new(n.x * nm + u.x * um, n.y * nm + u.y * um, (zs.min + zs.max) / 2.0)
      { c: c, n: n, w: ub - ua, h: zs.max - zs.min, t: nb - na }
    rescue StandardError => e
      DabinProposal.log("목공 정면 찾기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 평면도 위 표시: 번호 · 자리(가운데) · 바닥에 비친 모양 → 제안서에 넘길 목록
    def self.wood_marks(list, geo)
      fxy = nil
      if geo
        ctr, right, upv, gw, gh = geo
        fxy = lambda { |q| v = q - ctr; [((v % right) / gw + 0.5).round(4), (0.5 - (v % upv) / gh).round(4)] }
      end
      list.each_with_index.map do |it, i|
        h = { 'no' => i + 1, 'kind' => it[:kind], 'name' => it[:name], 'note' => it[:note].to_s, 'fins' => (it[:fins] || []), 'pid' => it[:pid] }
        if fxy && it[:rects]                                   # 걸레받이 · 몰딩: 조각마다 네모
          h['polys'] = it[:rects].map { |cs| cs.map { |q| fxy.call(q) } }
          if it[:kind] == 'insul' && h['polys'].first          # 단열은 번호를 찍을 자리가 있어야 한다 (첫 조각의 가운데)
            h['x'] = (h['polys'].first.sum { |q| q[0] } / 4.0).round(4); h['y'] = (h['polys'].first.sum { |q| q[1] } / 4.0).round(4)
          end
        elsif fxy && (it[:c] || it[:faces] || it[:e].valid?)
          if it[:faces]                                        # 묶지 않은 가벽: 면들의 둘레 네모
            bb = Geom::BoundingBox.new
            it[:faces].each { |f| bb.add(f.bounds) if f.valid? }
            cs = [[bb.min.x, bb.min.y], [bb.max.x, bb.min.y], [bb.max.x, bb.max.y], [bb.min.x, bb.max.y]].map { |x, y| Geom::Point3d.new(x, y, bb.min.z) }
          elsif it[:c]                                         # 우물천장: 가운데와 크기로
            cs = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map { |sx, sy| Geom::Point3d.new(it[:c].x + sx * it[:w] / 2.0, it[:c].y + sy * it[:l] / 2.0, it[:c].z) }
          else
            b = it[:e].definition.bounds
            cs = [[b.min.x, b.min.y], [b.max.x, b.min.y], [b.max.x, b.max.y], [b.min.x, b.max.y]].map { |x, y| Geom::Point3d.new(x, y, b.min.z).transform(it[:wt]) }
          end
          poly = cs.map { |q| fxy.call(q) }
          h['poly'] = poly; h['x'] = (poly.sum { |q| q[0] } / 4.0).round(4); h['y'] = (poly.sum { |q| q[1] } / 4.0).round(4)
        end
        h
      end
    end

    def self.furniture(model)
      out = []
      walk(model.entities, Geom::Transformation.new, 0) do |e, wt|
        k = e.get_attribute('DabinFurniture', 'kind').to_s
        if e.get_attribute('DabinJungmun', 'door')          # 중문 루비로 만든 중문: 가구처럼 한 쪽을 쓴다 (정면에서 본 모습 + 색)
          jn = e.name.to_s.strip
          jy = Geom::Vector3d.new(wt.yaxis.x, wt.yaxis.y, 0)
          jy = Geom::Vector3d.new(0, 1, 0) if jy.length.to_f < 1.0e-6
          jy.normalize!
          out << { reuse: furn_reuse?(e), e: e, wt: wt, pid: e.persistent_id, kind: '중문', name: (jn.empty? ? '중문' : jn), back: jy,
                   door: mat_info(part_mat(e.definition.entities, /프레임|문짝/, e.material) || e.material), glass: jungmun_glass(e), items: [], specials: [] }
          next :stop
        end
        if e.get_attribute('DabinAppliance', 'item').to_s == 'fridge_cab'      # 다빈 가전 루비로 짠 냉장고장도 가구다
          items = furn_items(e.definition.entities, wt, [])
          out << { reuse: furn_reuse?(e), e: e, wt: wt, pid: e.persistent_id, kind: '키큰장', name: '냉장고장', back: back_dir(model, e, wt),
                   door: mat_info(e.material || part_mat(e.definition.entities, /문|도어/, nil)), top: nil, items: items, specials: furn_specials(e, wt, items) }
          next :stop
        end
        unless FURN_KIND[k]
          # 가구 루비로 만들지 않았어도, 이름(그룹·컴포넌트 이름)에 "가구"가 들어 있으면 가구로 본다
          next if e.get_attribute('DabinFurniture', 'kind') || e.get_attribute('DabinFurniture', 'leg')
          # 직접 만든 가구: 이름에 "가구"나 가구 종류(하부장 · 상부장 · 붙박이장 · 신발장 …)가 들어 있으면 가구로 본다
          gn = [e.is_a?(Sketchup::Group) ? e.name.to_s : e.name.to_s, e.definition.name.to_s].find { |t| t =~ FURN_WORD }
          if gn.nil? && (tg = Read.tag_word(e)) =~ FURN_WORD          # 이름이 없어도 가구 태그(하부장 · 붙박이장 …)에 넣어 두면 가구다
            own = e.name.to_s.strip
            gn = own.empty? || own =~ NO_NAME ? tg : own
          end
          next unless gn
          next if hold_furn?(e)                  # 가구 루비로 만든 가구를 싸고 있는 묶음이면, 그 안의 가구를 읽는다
          b = e.definition.bounds
          next if [(b.max.x - b.min.x).to_f, (b.max.y - b.min.y).to_f, (b.max.z - b.min.z).to_f].max > 6000.0 * MM
          area = Hash.new(0.0)
          grab = lambda do |ents, depth, inherit|
            ents.each do |x|
              if x.is_a?(Sketchup::Face) then (m = x.material || inherit) && (area[m] += x.area)
              elsif depth < 3 && (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) then grab.call(x.definition.entities, depth + 1, x.material || inherit)
              end
            end
          end
          grab.call(e.definition.entities, 0, e.material)
          # 색: 이름 있는 재질만, 넓게 쓴 순서로 — 가장 넓은 것 = 주 색상, 그다음 둘 = 포인트 색상 (전체의 8% 넘게 쓴 것만). 상판은 따로 적는다
          topm = part_mat(e.definition.entities, /상판/, e.material)
          tot = area.values.sum
          named = area.select { |m, _| m.valid? && !DabinProposal.no_name_mat?(m.display_name.to_s) }.sort_by { |_, a| -a }
          dom = named[0]
          pts = named[1..-1].to_a.reject { |m, _| m == topm }.select { |_, a| tot > 0 && a / tot >= 0.08 }.first(2)
          items = furn_items(e.definition.entities, wt, [])
          title = gn.strip.sub(/\s*(?:\d+(?:\.\d+)?(?:\s*[×xX+]\s*\d+(?:\.\d+)?)+|\d{3,}(?:\.\d+)?)\s*(?:mm)?\s*\z/, '').strip
          title = gn.strip if title.empty?
          out << { reuse: furn_reuse?(e), e: e, wt: wt, pid: e.persistent_id, kind: '가구', name: title, back: back_dir(model, e, wt), door: mat_info(dom && dom[0]),
                   top: mat_info(topm), wood: mat_info(pts[0] && pts[0][0]), wood2: mat_info(pts[1] && pts[1][0]), items: items, specials: furn_specials(e, wt, items) }
          next :stop
        end
        faucets = [(JSON.parse(e.get_attribute('DabinFurniture', 'cfg', '{}').to_s)['faucet'].to_s rescue '')]
        items = furn_items(e.definition.entities, wt, faucets)
        faucets.reject!(&:empty?)
        items.each { |it| it[0] = '수전' if it[0] == '기타' && faucets.include?(it[1]) }
        nm = e.name.to_s.strip
        title = nm.empty? ? FURN_KIND[k] : nm.split(' · ').first.to_s.sub(/\s*\(안 만든.*\z/, '')
        # 가구 쪽 제목에는 치수를 적지 않는다 ("하부장 세트 598 + 2000" → "하부장 세트", "붙박이장 3589×2400×620" → "붙박이장")
        title = title.sub(/\s*(?:\d+(?:\.\d+)?(?:\s*[×xX+]\s*\d+(?:\.\d+)?)+|\d{3,}(?:\.\d+)?)\s*(?:mm)?\s*\z/, '').strip
        title = FURN_KIND[k] if title.empty?
        out << { reuse: furn_reuse?(e), both: furn_both?(e), e: e, wt: wt, pid: e.persistent_id, kind: FURN_KIND[k], name: title,
                 door: mat_info(e.material || part_mat(e.definition.entities, /\A(?!.*(옆판|틈|찬넬|따냄|뒷판|선반)).*(문|서랍|도어)/, nil)),      # 겉에서 보이는 색 = 가구에 칠한 색 (속·목대 색은 적지 않는다)
                 top: mat_info(part_mat(e.definition.entities, TOP_PART, e.material) || set_top_mat(e)), niche: (nc = niche_mat(e)), wood: nil, wood2: nil, items: items, specials: furn_specials(e, wt, items) }
        # 포인트 색상: 오픈장 색 · 상판 색과 같은 재질은 다시 적지 않는다 (상판 색이 '상판 색상'과 '포인트 색상'에 두 번 적히지 않게)
        lastf = out.last
        xm = extra_mats(e, e.material).reject { |q| (nc && q[0] == nc[0]) || (lastf[:top] && q[0] == lastf[:top][0]) }
        lastf[:wood] = xm[0]; lastf[:wood2] = xm[1]
        :stop
      end
      # 가구 안(오픈장·상부장 밑 등)에 넣은 간접등: 그 가구 쪽의 "들어가는 것"에도 적는다 (번호는 조명 배치도의 간접등 번호)
      coves = lights(model).select { |l| l[1] == 'cove' }
      out.each do |fu|
        b = fu[:e].definition.bounds
        inv = fu[:wt].inverse
        coves.each do |l|
          q = inv * l[2]
          pad = 60.0 * MM
          next unless q.x >= b.min.x - pad && q.x <= b.max.x + pad && q.y >= b.min.y - pad && q.y <= b.max.y + pad && q.z >= b.min.z - pad && q.z <= b.max.z + pad
          fu[:items] << ['간접등', "#{Html.circ(l[6]['no'])} #{l[7]} · #{(l[6]['len'].to_f / 1000.0).round(1)}m".squeeze(' '), l[2], "간접등|#{l[6]['no']}", nil]
        end
      end
      # 가구 묶음 안에 넣지 않고 가구 자리에 따로 놓은 소스(콘센트처럼 소스 보관함 · 소스넣기로 넣은 것)도 그 가구의 "들어가는 것"에 적는다
      srcs = source_all(model)
      out.each do |fu|
        b = fu[:e].definition.bounds
        inv = fu[:wt].inverse
        pad = 60.0 * MM
        srcs.each do |on, e, wt|
          next unless on.is_a?(String) && e.valid?
          lsrc = (e.get_attribute('DabinLibrary', 'src') || e.definition.get_attribute('DabinLibrary', 'src')).to_s
          next unless !lsrc.empty? || lib_names.include?(on.unicode_normalize(:nfc)) || e.attribute_dictionary('DabinLight') || e.definition.attribute_dictionary('DabinLight')
          c = wt * e.definition.bounds.center
          q = inv * c
          next unless q.x >= b.min.x - pad && q.x <= b.max.x + pad && q.y >= b.min.y - pad && q.y <= b.max.y + pad && q.z >= b.min.z - pad && q.z <= b.max.z + pad
          next if fu[:items].any? { |it| it[5].equal?(e) }
          type = on =~ /콘센트/ ? '콘센트' : (on =~ /수전/ ? '수전' : (on =~ /후드|하츠/ ? '후드' : '소스'))
          fu[:items] << [type, on, c, "#{type}|s#{e.persistent_id}", nil, e, wt, true]
        end
      end
      # 가구에 직접 단 설명(설정창의 "이 가구에 설명 달기")도 특이사항으로: 단 자리 + 달 때 보던 방향
      fpids = out.map { |fu| fu[:pid] }
      # 장면에서 단 설명도, 단 곳이 가구이면 그 가구의 특이사항으로 같이 넣는다 (가구 줄의 버튼으로 달지 않아도 정면 확대 사진이 붙게):
      #   클릭한 것이 그 가구이거나, 단 자리가 그 가구 안(겉에서 30mm 안쪽까지)이면 그 가구 것으로 본다
      on_furn = lambda do |t|
        next nil if reuse_word?(t['text'].to_s) || skip_word?(t['text'].to_s)          # 재사용 · 미시공 표시는 가구 특이사항이 아니다
        next t['pid'] if t['pid'] && fpids.include?(t['pid'])
        q = Tags.pt(t['p'])
        tol = 30.0 * MM
        hit = out.find do |fu|
          begin
            l = fu[:wt].inverse * q
            bb = fu[:e].definition.bounds
            l.x >= bb.min.x - tol && l.x <= bb.max.x + tol && l.y >= bb.min.y - tol && l.y <= bb.max.y + tol && l.z >= bb.min.z - tol && l.z <= bb.max.z + tol
          rescue StandardError
            false
          end
        end
        hit ? hit[:pid] : nil
      end
      own_of = {}
      mine = Tags.list(model).select do |t|
        o = t['furn'] ? Tags.owner(model, t, fpids) : on_furn.call(t)
        own_of[t.object_id] = o
        !o.nil?
      end
      out.each do |fu|
        # 설명은 실제로 클릭한 가구의 것이다 (같은 이름의 가구가 둘일 때 다른 줄의 버튼으로 달았어도). 클릭한 것이 가구가 아니면 버튼을 누른 그 가구 것
        mine.select { |t| own_of[t.object_id] == fu[:pid] }.each do |t|
          break if fu[:specials].size >= 6
          q = Tags.pt(t['p'])
          # 핀을 붙인 쪽 면을 정면에서 똑바로 확대해서 본다: 가구의 앞·뒤·옆 네 방향 가운데, 붙일 때 보던 쪽에 가장 가까운 방향
          #   (ㄱ자 세트는 다리마다 방향이 다르므로 다리별 방향을 다 후보로 둔다)
          axes = ((JSON.parse(fu[:e].get_attribute('DabinFurniture', 'legs').to_s) rescue nil) || []).map do |lg|
            lg['t'].is_a?(Array) && lg['t'].size == 16 ? (fu[:wt] * Geom::Transformation.new(lg['t'])).yaxis : nil
          end.compact
          axes = [fu[:back] || fu[:wt].yaxis] if axes.empty?
          cands = axes.flat_map do |v|
            v2 = Geom::Vector3d.new(v.x, v.y, 0)
            next [] if v2.length.to_f < 1.0e-6
            v2.normalize!
            sd = v2 * Z_AXIS
            [v2, v2.reverse, sd, sd.reverse]
          end
          next if cands.empty?
          eye = t['e'].is_a?(Array) && t['e'].size == 3 ? Tags.pt(t['e']) : nil
          look = eye ? Geom::Vector3d.new(q.x - eye.x, q.y - eye.y, 0) : nil
          dv = look && look.length.to_f > 1.0e-6 ? cands.max_by { |c| c % look } : cands.first
          dv = dv.clone
          rt = dv * Z_AXIS; rt.normalize!
          hw = 130.0 * MM
          pts = [[-1, -1], [1, -1], [1, 1], [-1, 1]].map { |i, j| Geom::Point3d.new(q.x + (rt.x * i + dv.x * j) * hw, q.y + (rt.y * i + dv.y * j) * hw, q.z) }
          fu[:specials] << { desc: t['text'].to_s, pts: pts, c: q, dir: dv, w: 600.0 * MM, h: 440.0 * MM, dep: hw * 2, manual: true }
        end
      end
      plan_rows(out, model)
      out = out.each_with_index.sort_by { |f, i| [f[:kind] == '중문' ? 0 : 1, i] }.map(&:first)          # 중문 쪽은 가구 쪽들 앞에
      join_rows(out)
    rescue StandardError => e
      DabinProposal.log("가구 읽기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
      []
    end

    # 도안으로 만든 장(ㄱ자 싱크대 · 아일랜드): 구역마다 하부장이 따로 서고, 상판 · 옆판 · 막음은 그 밖에 따로 놓인 객체다.
    #   상판에 적혀 있는 도안 테두리 안의 하부장들을 한 가구로 묶는다 → 제안서에 한 쪽으로, 상판 · 옆판까지 같이 찍히고 상판 색도 적힌다
    def self.plan_rows(out, model)
      tops = []
      walk(model.entities, Geom::Transformation.new, 0) do |e, wt|
        next unless e.get_attribute('DabinFurniture', 'kind').to_s == 'ptop'
        info = (JSON.parse(e.get_attribute('DabinFurniture', 'ptop').to_s) rescue nil)
        tops << [e, wt, info['region'], (JSON.parse(e.get_attribute('DabinFurniture', 'pbox').to_s) rescue nil)] if info.is_a?(Hash) && info['region'].is_a?(Array) && info['region'].size >= 3
        :stop
      end
      return out if tops.empty?
      inpoly = lambda do |px, py, poly|
        c = false; j = poly.size - 1
        poly.each_with_index do |a, i|
          b = poly[j]
          c = !c if ((a[1] > py) != (b[1] > py)) && px < (b[0] - a[0]) * (py - a[1]) / (b[1] - a[1]) + a[0]
          j = i
        end
        c
      end
      taken = {}.compare_by_identity
      tops.each do |tg, twt, region, pb|
        ptr = twt * tg.transformation.inverse                 # 상판이 놓인 묶음 → 모델 (도안 테두리는 그 묶음 안의 좌표로 적혀 있다)
        inv = ptr.inverse
        inside = lambda { |q| l = inv * q; inpoly.call(l.x.to_f, l.y.to_f, region) }
        mem = out.select do |f|
          next false if taken[f] || !%w[lower set island].include?(f[:e].get_attribute('DabinFurniture', 'kind').to_s)
          inside.call(f[:wt] * f[:e].definition.bounds.center)
        end
        next if mem.empty?
        mem.each { |f| taken[f] = true }
        main = mem.max_by { |f| f[:e].definition.bounds.diagonal.to_f }
        rest = mem - [main]
        parts = tg.parent.entities.grep(Sketchup::Group).select do |g|
          next false unless g.valid? && !g.hidden? && g.layer.visible? && !g.equal?(tg)
          next false unless g.get_attribute('DabinFurniture', 'kind').to_s == 'pside' || g.name.to_s == '막음'
          c = g.bounds.center
          inpoly.call(c.x.to_f, c.y.to_f, region)
        end
        main[:mates] = rest.map { |q| { e: q[:e], wt: q[:wt], pset: true } } + parts.map { |g| { e: g, wt: ptr * g.transformation, pset: true } } + [{ e: tg, wt: twt, pset: true }]
        main[:pset] = true                                    # (곁의 물건을 따로 또 복사하지 않는다 — 묶인 것이 전부다)
        tf = tg.definition.entities.grep(Sketchup::Face).select { |x| x.normal.z > 0.99 && x.material }.max_by { |x| x.area }
        main[:top] = mat_info((tf && tf.material) || tg.material) || main[:top]
        zones = pb.is_a?(Hash) && pb['zones'].is_a?(Array) ? pb['zones'] : []
        walls = pb.is_a?(Hash) && pb['walls'].is_a?(Array) ? pb['walls'] : []
        seat = zones.any? { |z| z.is_a?(Hash) && z['kind'].to_s == 'seat' }
        main[:name] = seat || (!walls.empty? && walls.none?) ? '아일랜드' : '하부장'
        # 사진 방향: 꺾인 것(ㄱ자)은 안쪽에서 — 장마다의 벽 쪽 방향을 더한 쪽을 본다. 문이 서로 반대쪽을 보는 것(아일랜드)은 뒤에서도 한 장 더
        ys = mem.map { |q| y = q[:wt].yaxis; v = Geom::Vector3d.new(y.x, y.y, 0); v.length.to_f < 1.0e-6 ? nil : v.normalize }.compact
        dirs = []
        ys.each { |v| dirs << v unless dirs.any? { |d| (d % v) > 0.9 } }
        if dirs.size >= 2 && dirs.any? { |v| (v % dirs[0]).abs < 0.5 }
          sum = Geom::Vector3d.new(dirs.sum { |v| v.x }, dirs.sum { |v| v.y }, 0)
          if sum.length.to_f > 0.3
            sum.normalize!
            mx = main[:wt].xaxis; my = main[:wt].yaxis
            main[:jdir] = [Geom::Vector3d.new(mx.x, mx.y, 0).normalize, Geom::Vector3d.new(my.x, my.y, 0).normalize, Geom::Vector3d.new(sum.x, sum.y, -0.5)]
          end
        end
        main[:both] = true if seat || dirs.any? { |v| (v % dirs[0]) < -0.5 }
        rest.each do |q|
          main[:items].concat(q[:items] || [])
          main[:specials] = ((main[:specials] || []) + (q[:specials] || [])).first(6)
          main[:door] ||= q[:door]
          main[:niche] ||= q[:niche]
          ([q[:wood], q[:wood2]].compact).each do |w|
            have = [main[:door], main[:top], main[:wood], main[:wood2]].compact.map { |v| v[0] }
            next if have.include?(w[0])
            if main[:wood].nil? then main[:wood] = w
            elsif main[:wood2].nil? then main[:wood2] = w
            end
          end
          out.delete(q)
        end
        # 상판과 같은 색을 포인트 색으로 한 번 더 적지 않는다 (막음에 상판 색을 칠한 경우 등)
        main[:wood] = nil if main[:wood] && main[:top] && main[:wood][0] == main[:top][0]
        main[:wood2] = nil if main[:wood2] && main[:top] && main[:wood2][0] == main[:top][0]
        (main[:wood] = main[:wood2]; main[:wood2] = nil) if main[:wood].nil? && main[:wood2]
      end
      out
    rescue StandardError => e
      DabinProposal.log("도안 가구 묶기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
      out
    end

    # 가구가 평면도 그림 안에서 차지한 자리 (묶인 가구는 장마다 하나씩): { 'polys' => [[[x, y] × 4], …], 'x' =>, 'y' => }  (geo = 평면도 카메라 정보)
    def self.plan_mark(fu, geo)
      return nil unless geo
      ctr, right, upv, gw, gh = geo
      fxy = lambda { |q| v = q - ctr; [((v % right) / gw + 0.5).round(4), (0.5 - (v % upv) / gh).round(4)] }
      list = [fu] + (fu[:mates] || []).select { |mt| k = mt[:e].get_attribute('DabinFurniture', 'kind').to_s; k != 'ptop' && k != 'pside' }
      polys = list.map do |q|
        next nil unless q[:e].valid?
        b = q[:e].definition.bounds
        [[b.min.x, b.min.y], [b.max.x, b.min.y], [b.max.x, b.max.y], [b.min.x, b.max.y]].map { |x, y| fxy.call(Geom::Point3d.new(x, y, b.min.z).transform(q[:wt])) }
      end.compact
      return nil if polys.empty?
      all = polys.flatten(1)
      { 'polys' => polys, 'x' => ((all.map(&:first).min + all.map(&:first).max) / 2.0).round(4), 'y' => ((all.map(&:last).min + all.map(&:last).max) / 2.0).round(4) }
    rescue StandardError
      nil
    end

    # 나란히 붙여 짠 키 큰 가구(냉장고장 · 홈바장 · 키큰장 · 붙박이장)는 한 가구로 묶는다 → 제안서에 한 쪽으로 나온다
    #   대표 하나에 나머지를 mates 로 달고(사진 찍을 때 같이 놓는다), 들어가는 것·특이사항은 합친다
    def self.join_rows(out)
      cand = out.select { |f| %w[키큰장 붙박이장].include?(f[:kind]) }
      return out if cand.size < 2
      box = {}.compare_by_identity                 # (가구 기록은 묶으면서 내용이 바뀐다 → 내용이 아니라 그 기록 자체로 찾아야 한다. 안 그러면 둘째 묶음부터 못 찾아 오류가 났다)
      cand.each do |f|
        bb = Geom::BoundingBox.new
        db = f[:e].definition.bounds
        (0..7).each { |i| bb.add(db.corner(i).transform(f[:wt])) }
        box[f] = bb
      end
      pad = 30.0 * MM
      touch = lambda do |a, b|
        a.min.x <= b.max.x + pad && b.min.x <= a.max.x + pad && a.min.y <= b.max.y + pad && b.min.y <= a.max.y + pad &&
          [a.max.z, b.max.z].min - [a.min.z, b.min.z].max > 300.0 * MM
      end
      seen = {}.compare_by_identity
      cand.each do |f|
        next if seen[f]
        grp = [f]; seen[f] = true; i = 0
        while i < grp.size
          cand.each { |o| next if seen[o] || o[:reuse] != f[:reuse] || !touch.call(box[grp[i]], box[o]); seen[o] = true; grp << o }
          i += 1
        end
        next if grp.size < 2
        main = grp.find { |q| q[:e].get_attribute('DabinFurniture', 'kind') } || grp.first      # 방향을 아는 가구(가구 루비로 만든 것)를 대표로
        ax = main[:wt].xaxis
        grp.sort_by! { |q| c = box[q].center; c.x * ax.x + c.y * ax.y }                         # 이름은 놓인 순서대로
        rest = grp - [main]
        main[:name] = grp.map { |q| q[:name].to_s.split(' ').first.to_s }.reject(&:empty?).uniq.join(' + ')          # 같은 가구끼리 이어진 것은 이름을 한 번만 ("신발장 + 신발장" → "신발장")
        # ㄱ자·ㄷ자로 꺾여 붙은 가구: 사진은 안쪽(두 장이 마주 보는 사이)에서 찍는다 — 장마다의 벽 쪽 방향을 더한 쪽을 본다
        ys = grp.map { |q| y = q[:wt].yaxis; v = Geom::Vector3d.new(y.x, y.y, 0); v.length.to_f < 1.0e-6 ? nil : v.normalize }.compact
        dirs = []
        ys.each { |v| dirs << v unless dirs.any? { |d| (d % v) > 0.9 } }
        if dirs.size >= 2 && dirs.any? { |v| (v % dirs[0]).abs < 0.5 }
          sum = Geom::Vector3d.new(dirs.sum { |v| v.x }, dirs.sum { |v| v.y }, 0)
          if sum.length.to_f > 0.3
            sum.normalize!
            mx = main[:wt].xaxis; my = main[:wt].yaxis
            main[:jdir] = [Geom::Vector3d.new(mx.x, mx.y, 0).normalize, Geom::Vector3d.new(my.x, my.y, 0).normalize, Geom::Vector3d.new(sum.x, sum.y, -0.5)]
          end
        end
        main[:mates] = rest.map { |q| { e: q[:e], wt: q[:wt] } }
        # 묶인 가구마다 문 색이 다르면 색마다 한 줄씩 적는다 (대표 가구 색만 나오지 않게)
        seenc = {}
        main[:finx] = grp.map { |q| q[:door] ? [q[:name].to_s.split(' ').first.to_s, q[:door]] : nil }.compact
                         .reject { |_, d| k = "#{d[0]}|#{d[1].join(',')}"; dup = seenc[k]; seenc[k] = true; dup }
        main[:finx] = nil if main[:finx].size < 2
        rest.each do |q|
          main[:items].concat(q[:items] || [])
          main[:specials] = ((main[:specials] || []) + (q[:specials] || [])).first(6)
          main[:door] ||= q[:door]
          main[:niche] ||= q[:niche]
          ([q[:wood], q[:wood2]].compact).each do |w|          # 묶인 가구의 포인트 색도 모은다 (같은 색은 한 번만)
            have = [main[:door], main[:wood], main[:wood2]].compact.map { |v| v[0] }
            next if have.include?(w[0])
            if main[:wood].nil? then main[:wood] = w
            elsif main[:wood2].nil? then main[:wood2] = w
            end
          end
          out.delete(q)
        end
      end
      out
    rescue StandardError => e
      DabinProposal.log("이어진 가구 묶기 오류: #{e.class}: #{e.message}")
      out
    end

    # 따로 놓인 가전 (다빈 가전 루비로 넣은 냉장고 등): 종류마다 [이름, 물건, 놓인 자리, 개수]
    def self.appliances(model)
      h = {}
      walk(model.entities, Geom::Transformation.new, 0) do |e, wt|
        pr = product(e)
        next unless pr
        if pr[0] == '가전' && !pr[1].to_s.empty? && e.get_attribute('DabinAppliance', 'item').to_s != 'robo'
          (h[pr[1].to_s] ||= [pr[1].to_s, e, wt, 0])[3] += 1
        end
        :stop
      end
      h.values
    rescue StandardError => e
      DabinProposal.log("가전 읽기 오류: #{e.class}: #{e.message}")
      []
    end

    # 미리보기용 등기구 사진: 종류마다 하나를 집 위 먼 허공에 잠깐 복사해 놓고 그 물건만(배경 없이) 같은 각도로 찍은 뒤 지운다.
    #   한 번 찍은 것은 루비 폴더에 두고 다시 쓴다. → { "종류|이름" => 파일 }
    def self.light_shots(model, lights)
      dir = File.join(File.dirname(__FILE__), '_info', 'lightshots')
      FileUtils.mkdir_p(dir)
      tag = File.basename(model.path.to_s, '.*')
      out = {}
      todo = []
      seen = {}
      lights.each do |l|
        key = "#{l[1]}|#{l[0]}"
        next if seen[key] || l[1].to_s == 'cove'
        seen[key] = true
        f = File.join(dir, "#{("#{tag}|#{key}|#{l[3].definition.name}").unpack('U*').inject(7) { |h, c| (h * 131 + c) % 2_147_483_647 }.to_s(36)}_3.png")
        out[key] = f
        todo << [l, f] unless File.exist?(f)
      end
      return out if todo.empty?
      view = model.active_view
      c0 = view.camera
      keep = [c0.eye, c0.target, c0.up, c0.perspective?, (c0.perspective? ? c0.fov : nil), (c0.perspective? ? nil : c0.height)]
      bb = Make.visible_bounds(model)
      far = Geom::Point3d.new(bb.center.x, bb.center.y, bb.max.z + 40_000.0 * MM)
      begin
        todo.each do |l, f|
          cp = nil
          begin
            cp = Make.tmp_add(model, l[3].definition, Geom::Transformation.translation(far - l[4].origin) * l[4])
            c = cp.bounds.center
            dg = [cp.bounds.diagonal.to_f, 30.0 * MM].max
            v = Geom::Vector3d.new(-0.5, -0.7, -0.55); v.length = dg * 1.7
            cam = Sketchup::Camera.new(c.offset(v), c, Z_AXIS)
            cam.perspective = true
            cam.fov = 30.0
            view.camera = cam
            plain_bg(model) { view.write_image({ filename: f, width: 520, height: 416, antialias: true, transparent: true, compression: 0.9 }) }
          ensure
            Make.tmp_erase(model, cp)
          end
        end
      ensure
        e, t, u, per, fov, hgt = keep
        back = Sketchup::Camera.new(e, t, u)
        back.perspective = per
        per ? (back.fov = fov if fov) : (back.height = hgt if hgt)
        view.camera = back
      end
      out
    rescue StandardError => e
      DabinProposal.log("등기구 사진 오류: #{e.class}: #{e.message}")
      {}
    end

    # 배치도에 찍을 표시: 평면도 그림 안의 자리(0..1). geo = [그림 가운데, 오른쪽, 위쪽, 그림 가로, 그림 세로]
    def self.light_marks(lights, geo)
      ctr, right, upv, gw, gh = geo
      fxy = lambda { |q| v = q - ctr; [((v % right) / gw + 0.5).round(4), (0.5 - (v % upv) / gh).round(4)] }
      lights.map do |l|
        x, y = fxy.call(l[2])
        it = { 'name' => l[0], 'kind' => l[1].to_s, 'x' => x, 'y' => y }
        if l[6] && l[6]['a']          # 간접등: 선 + 번호
          it['x1'], it['y1'] = fxy.call(l[6]['a'])
          it['x2'], it['y2'] = fxy.call(l[6]['b'])
          it['rgb'] = l[5][1] if l[5]
          it['no'] = l[6]['no']
        end
        it
      end
    end

    # 스위치 · 콘센트: 소스 보관함의 '스위치' 탭과 이름에 '콘센트'가 들어간 탭에서 넣은 것 → [[:sw/:oc, 제품 이름, 자리(모델 좌표), 구 수, []], …]
    def self.elec(model)
      out = []
      walk(model.entities, Geom::Transformation.new, 0) do |e, wt|
        src = (e.get_attribute('DabinLibrary', 'src') || e.definition.get_attribute('DabinLibrary', 'src')).to_s
        next if src.empty?
        tab, nm = src.split('/', 2)
        kind = tab == '스위치' ? :sw : (tab.to_s.include?('콘센트') ? :oc : nil)
        next :stop if kind.nil? || nm.to_s.empty?
        g = nm[/(\d+)\s*구/, 1].to_i
        names = []
        if kind == :sw
          g = [[g, 1].max, 6].min
        end
        out << [kind, nm.to_s, wt * e.definition.bounds.center, g, names]
        :stop
      end
      return out if out.empty?
      hb = Make.visible_bounds(model)          # 집 밖 멀리 떨어져 있는 것은 뺀다 (조명과 같은 기준)
      pad = 1000.0 * MM
      out.select do |l|
        q = l[2]
        q.x >= hb.min.x - pad && q.x <= hb.max.x + pad && q.y >= hb.min.y - pad && q.y <= hb.max.y + pad && q.z >= hb.min.z - pad && q.z <= hb.max.z + pad
      end
    rescue StandardError => e
      DabinProposal.log("스위치·콘센트 읽기 오류: #{e.class}: #{e.message}")
      []
    end

    # 글자 폭 어림(mm): 한글은 글자 크기만큼, 영문·숫자는 그 절반쯤
    def self.text_mm(t, fs)
      t.to_s.each_char.sum { |c| c == ' ' ? fs * 0.3 : (c.ord > 0x2e80 ? fs * 0.97 : fs * 0.58) }
    end

    ELEC_W = 255.0 unless const_defined?(:ELEC_W)          # 스위치·콘센트 쪽의 평면도 그림 너비(mm)

    # 스위치 쪽·콘센트 쪽에 찍을 표시와 그 옆 글 자리 (평면도 그림 안의 자리 0..1, 글은 서로 겹치지 않게 비켜 놓는다)
    #   → { 'sw' => [{x,y,g,names,side,lx,ly,ln}], 'oc' => [{x,y,text,side,lx,ly,ln}], 'sum' => {'sw','oc'}, 'prod' => {'sw','oc'} }
    def self.elec_marks(list, geo)
      ctr, right, upv, gw, gh = geo
      fxy = lambda { |q| v = q - ctr; [(v % right) / gw + 0.5, 0.5 - (v % upv) / gh] }
      mw = ELEC_W
      mh = ELEC_W * gh / gw
      sw = list.select { |l| l[0] == :sw }.map do |l|
        x, y = fxy.call(l[2])
        txt = "#{l[3]}구 스위치"
        { 'x' => x, 'y' => y, 'g' => l[3], 'text' => txt, :w => text_mm(txt, 2.9) + 4.2, :h => 5.4, :mw => 2.5, :mh => 2.5 }
      end
      ocs = []
      list.select { |l| l[0] == :oc }.each do |l|          # 평면도에서 같은 자리(위아래로 겹치거나 바로 옆)는 한 표시로 모은다
        c = ocs.find { |o| o.any? { |m| Math.hypot(m[2].x - l[2].x, m[2].y - l[2].y) < 200.0 * MM } }
        c ? c << l : ocs << [l]
      end
      oc = ocs.map do |grp|
        x, y = fxy.call(Geom::Point3d.new(grp.sum { |m| m[2].x } / grp.size, grp.sum { |m| m[2].y } / grp.size, grp[0][2].z))
        cnt = Hash.new(0)
        grp.each { |m| cnt[m[3]] += 1 }
        txt = cnt.keys.sort.reverse.map { |g| (g > 0 ? "#{g}구 콘센트" : '콘센트') + (cnt[g] > 1 ? " ×#{cnt[g]}" : '') }.join(' + ')
        zs = grp.map { |m| m[2].z }
        txt += ' (위·아래)' if grp.size > 1 && (zs.max - zs.min) > 150.0 * MM
        { 'x' => x, 'y' => y, 'text' => txt, :w => text_mm(txt, 2.9) + 4.2, :h => 5.4, :mw => 2.5, :mh => 2.5 }
      end
      [sw, oc].each { |its| elec_place(its, mw, mh) }
      gs = Hash.new(0)
      list.select { |l| l[0] == :sw }.each { |l| gs[l[3]] += 1 }
      og = Hash.new(0)
      list.select { |l| l[0] == :oc }.each { |l| og[l[3]] += 1 }
      prod = lambda { |k| list.select { |l| l[0] == k }.map { |l| l[1].sub(/\s*\d+\s*구/, '').gsub(/\s+/, ' ').strip }.uniq.first(4) }
      { 'sw' => sw.map { |h| h.reject { |k, _| k.is_a?(Symbol) } }, 'oc' => oc.map { |h| h.reject { |k, _| k.is_a?(Symbol) } },
        'sum' => { 'sw' => "스위치 #{gs.values.sum}개 (#{gs.keys.sort.map { |g| "#{g}구 #{gs[g]}" }.join(' · ')})",
                   'oc' => "콘센트 #{og.keys.sort_by { |g| g > 0 ? g : 99 }.map { |g| "#{g > 0 ? "#{g}구" : '기타'} #{og[g]}개" }.join(' · ')}" },
        'prod' => { 'sw' => prod.call(:sw), 'oc' => prod.call(:oc) } }
    rescue StandardError => e
      DabinProposal.log("스위치·콘센트 자리 오류: #{e.class}: #{e.message}")
      { 'sw' => [], 'oc' => [], 'sum' => {}, 'prod' => {} }
    end

    # 표시 옆에 글 상자를 놓는다: 바로 옆(오른쪽 → 왼쪽)부터 보고, 다른 글·표시와 겹치면 위아래·바깥으로 조금씩 비켜 놓는다. 비켜 놓은 글은 가는 선으로 표시와 잇는다
    def self.elec_place(its, mw, mh)
      hit = lambda { |a, b| a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3] }
      mk = its.map { |h| mx = h['x'] * mw; my = h['y'] * mh; [mx - h[:mw], my - h[:mh], mx + h[:mw], my + h[:mh]] }
      placed = []
      order = (0...its.size).sort_by { |i| [its[i]['y'], its[i]['x']] }
      order.each do |i|
        h = its[i]
        next if h[:w] <= 0.0
        mx = h['x'] * mw; my = h['y'] * mh
        best = nil
        catch(:done) do
          [0.0, 5.0, 10.0, 16.0].each do |out|
            (0..10).each do |k|
              (k.zero? ? [0.0] : [k * 3.2, -k * 3.2]).each do |dy|
                %w[r l].each do |sd|
                  lx = sd == 'r' ? mx + h[:mw] + 1.2 + out : mx - h[:mw] - 1.2 - out - h[:w]
                  ly = my - h[:h] / 2.0 + dy
                  r = [lx, ly, lx + h[:w], ly + h[:h]]
                  next if r[0] < 0.5 || r[1] < 0.5 || r[2] > mw - 0.5 || r[3] > mh - 0.5
                  bad = placed.count { |q| hit.call(r, [q[0] - 0.6, q[1] - 0.6, q[2] + 0.6, q[3] + 0.6]) } + mk.each_with_index.count { |q, j| j != i && hit.call(r, q) }
                  best = [bad, sd, r] if best.nil? || bad < best[0]
                  throw :done if bad.zero?
                end
              end
            end
          end
        end
        best ||= [0, 'r', [mx + h[:mw] + 1.2, my - h[:h] / 2.0, mx + h[:mw] + 1.2 + h[:w], my + h[:h] / 2.0]]
        _, sd, r = best
        placed << r
        px = [[mx, r[0]].max, r[2]].min
        py = [[my, r[1]].max, r[3]].min
        h['side'] = sd
        h['lx'] = ((sd == 'r' ? r[0] : r[2]) / mw).round(4)          # 오른쪽 글은 왼쪽 끝, 왼쪽 글은 오른쪽 끝 자리
        h['ly'] = (r[1] / mh).round(4)
        h['ln'] = [h['x'], h['y'], px / mw, py / mh].map { |v| v.round(4) }
      end
      its.each { |h| h['x'] = h['x'].round(4); h['y'] = h['y'].round(4) }
    end

    # 조명 수량표: [[종류, 이름, 개수, 색 이름, rgb, 길이 합(mm, 간접등만), 색온도], …] — 같은 제품이라도 색온도가 다르면 줄을 나눈다
    def self.light_table(lights)
      h = {}
      lights.each do |l|
        no = l[6] ? l[6]['no'] : nil
        r = (h[[l[1].to_s, l[0].to_s, l[7].to_s, no]] ||= [l[1].to_s, l[0].to_s, 0, (l[5] ? l[5][0] : nil), (l[5] ? l[5][1] : nil), 0.0, l[7].to_s, no])
        r[2] += 1
        r[5] += l[6]['len'].to_f if l[6]
      end
      h.values.sort_by { |r| [r[0] == 'cove' ? 1 : 0, r[0], r[1], r[6], r[7].to_i] }
    end

    def self.reuse_word?(s)
      s.to_s.include?('재사용')
    end

    # 미시공 구역 표시: 이름에 "미시공"이 들어간 재질(미시공 · 미시공1 …)을 면에 입힌 것
    def self.skip_word?(s)
      s.to_s.include?('미시공')
    end

    def self.skip_mat?(m)
      m && m.valid? && skip_word?(m.display_name)
    end

    # 시공 부위 표시: 이름에 "시공 부위"(시공부위)가 들어간 재질을 면에 입힌 것 (미시공은 아니다)
    def self.work_word?(s)
      t = s.to_s
      !t.include?('미시공') && (t.include?('시공 부위') || t.include?('시공부위'))
    end

    def self.work_mat?(m)
      m && m.valid? && work_word?(m.display_name)
    end

    # 미시공 재질을 입힌 수평면(천장 등)들: [[꼭짓점(모델 좌표)…], 재질]  — 미시공 재질이 모델에 없으면 아무것도 훑지 않는다
    def self.skip_faces(model)
      return [] unless model.materials.any? { |m| skip_word?(m.display_name) }
      out = []
      take = lambda do |ents, tr, inh, depth|
        ents.each do |x|
          if x.is_a?(Sketchup::Face)
            m = [x.material, x.back_material, (x.material.nil? ? inh : nil)].find { |q| skip_mat?(q) }
            next unless m
            n = x.normal.transform(tr)
            next if n.length.to_f < 1.0e-9 || (n.z.to_f / n.length.to_f).abs < 0.5
            out << [x.outer_loop.vertices.map { |v| tr * v.position }, m]
          elsif (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) && depth < 4 && !x.hidden?
            take.call(x.definition.entities, tr * x.transformation, x.material || inh, depth + 1)
          end
        end
      end
      take.call(model.entities, Geom::Transformation.new, nil, 0)
      out
    rescue StandardError => e
      DabinProposal.log("미시공 구역 읽기 오류: #{e.class}: #{e.message}")
      []
    end

    # 천장을 끄고 찍는 그림(평면도·아이소)에서도 미시공 구역은 천장이 덮인 채로 보이게: 그 면만 잠깐 따로 그려 놓고 찍은 뒤 되돌린다 (모델에는 남지 않는다)
    def self.with_skip_ceil(model)
      fs = skip_faces(model)
      return yield if fs.empty?
      model.start_operation('미시공 구역 표시', true)
      begin
        g = model.entities.add_group
        fs.each do |pts, m|
          f = begin
            g.entities.add_face(pts)
          rescue StandardError
            nil
          end
          next unless f
          f.material = m
          f.back_material = m
        end
        yield
      ensure
        model.abort_operation
      end
    end

    # 이름이 "재사용" 뿐인가 (재사용1 · 재사용_2 처럼 숫자만 붙은 것 포함)
    def self.reuse_bare?(s)
      s.to_s.gsub('재사용', '').gsub(/[_\-()\[\]·#\d\s]+/, '').empty?
    end

    # 지금 화면에 보이는 것을 읽는다: 화면에 광선을 격자로 쏴서 닿는 면과 물건을 모은다
    # 욕실 기구처럼 "이름이 붙은 물건"인가 → 이름 (조명·문·몰딩·천장, 벽·바닥 같은 것, 아주 큰 묶음은 뺀다)
    # 장면에 보이는 "소스(넣은 물건)"인가 → 이름 / 루비가 만든 것(가구·문·젠다이·문턱·사람…)이면 :block (그 안은 더 안 본다) / 아니면 nil
    BLOCK_DICT = /\A(DABIN_(Jendai|JoinedFinish|TileFinish|Partition)_|TileEntry_|Dabin(People|Slab|Sash|Furniture|Arch|DoorFit|Jungmun|Curtain|Baseboard|Cove|Well|Lintel|Hinge))/
    def self.obj_block?(e)
      [e, e.definition].any? { |x| (ds = x.attribute_dictionaries) && ds.any? { |d| d.name.to_s =~ BLOCK_DICT } }
    end

    # 소스 보관함에 들어 있는 소스 이름들 (보관함 폴더의 파일 이름)
    FIN_SKIP = /\A(DabinSash|DabinPeople|DabinCurtain|DabinCove|DABIN_Partition_)/
    def self.fin_skip?(e)
      [e, e.definition].any? { |x| (ds = x.attribute_dictionaries) && ds.any? { |d| d.name.to_s =~ FIN_SKIP } }
    rescue StandardError
      false
    end

    LIB_BACKS = [[0, 1], [1, 0], [0, -1], [-1, 0]].freeze
    def self.lib_front(e)
      src = (e.get_attribute('DabinLibrary', 'src') || e.definition.get_attribute('DabinLibrary', 'src')).to_s
      root = File.join(File.dirname(__FILE__), '..', 'dabin_library', 'sources')
      f = src.empty? ? Dir.glob(File.join(root, '*', "#{e.definition.name.to_s.sub(/\s*#\d+\z/, '').strip}.json")).first : File.join(root, "#{src}.json")
      mm = f && File.exist?(f) ? (JSON.parse(File.read(f, encoding: 'UTF-8')) rescue {}) : {}
      bk = (mm['front'] || mm['back']).to_i
      bx, by = LIB_BACKS[bk % 4]
      [Geom::Vector3d.new(-bx, -by, 0), (mm['below'] ? true : false), mm['back'].to_i >= 4]
    rescue StandardError
      [Geom::Vector3d.new(0, -1, 0), false, false]
    end

    def self.obj_reset; @on = {}; @cands = nil; @extra_done = {}; @assign = nil; end

    # 타일 루비로 만든 것 가운데 장면 아래에 보여 줄 것: 젠다이(일체형 포함) · 욕조 → 이름
    def self.tile_thing(e)
      nm = [e.is_a?(Sketchup::Group) ? e.name.to_s.strip : '', e.definition.name.to_s.strip].find { |t| !t.empty? && t !~ NO_NAME }.to_s
      has = lambda { |d, k| [e, e.definition].any? { |x| (dd = x.attribute_dictionary(d)) && (k.nil? || dd[k]) } }
      if has.call('DABIN_TileFinish_v1', 'bath') || has.call('DABIN_Bath_v1', 'bath') || has.call('DABIN_Bath_v1', 'src')
        nm.empty? ? '욕조' : nm
      end
    rescue StandardError
      nil
    end

    # 가구 안의 소스 보관함 제품만 골라 후보에 넣는다 (가구의 판 · 문은 소스가 아니다)
    def self.furn_lib(ents, tr, out, depth = 0)
      ents.each do |x|
        next unless x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)
        next if x.hidden?
        t2 = tr * x.transformation
        if lib_item?(x)
          nm = obj_name(x)
          out << [nm, x, t2] if nm.is_a?(String)
        elsif depth < 2 && (x.get_attribute('DabinFurniture', 'kind') || x.get_attribute('DabinFurniture', 'leg'))
          furn_lib(x.definition.entities, t2, out, depth + 1)
        end
      end
    end

    # 모델 안의 소스 후보 전부 (소스 보관함 · 소스넣기 · 젠다이 · 욕조) → [[이름, 물건, 놓인 자리], …]
    def self.source_all(model)
      return @cands if @cands
      out = []
      walk(model.entities, Geom::Transformation.new, 0) do |e, wt|
        on = obj_name(e)
        if on == :block          # 타일 루비의 묶음 안에는 욕조 · 젠다이가 들어 있을 수 있으니 그 안은 더 본다
          if e.get_attribute('DabinFurniture', 'kind') || e.get_attribute('DabinFurniture', 'leg')
            furn_lib(e.definition.entities, wt, out)          # 가구 안에 넣은 소스 보관함 제품(수전 · 싱크볼 · 콘센트)도 장면에 보이면 그 장면에 적는다
            next :stop
          end
          tile = [e, e.definition].any? { |x| (ds = x.attribute_dictionaries) && ds.any? { |dd| dd.name.to_s =~ /\A(DABIN_TileFinish_|TileEntry_)/ } }
          tile ? nil : :stop
        elsif on
          out << [on, e, wt]
          :stop
        end
      end
      @cands = out
    end

    # 이 카메라(장면)에 보이는 소스: 화면 안에 절반 넘게 들어와 있고(끝에 걸친 것은 뺀다), 벽 같은 것에 완전히 가려지지 않은 것. 종류마다 하나씩
    CEIL_EQUIP = /스피커|디퓨저|스프링클러/ unless const_defined?(:CEIL_EQUIP)          # 천장설비: 장면 쪽 소스 사진에 넣지 않는다

    def self.scene_sources(model, cam, asp, off_too = false)
      eye = cam.eye; d = cam.direction; up = cam.up
      rt = d * up; rt.normalize!
      ty = cam.perspective? ? Math.tan(cam.fov.to_f * Math::PI / 360.0) : nil
      seen = {}
      res = []
      source_all(model).each do |on, e, wt|
        next unless e.valid?
        next if on.to_s =~ CEIL_EQUIP          # 천장설비(스피커 · 디퓨저 · 스프링클러)는 장면 쪽 소스 사진에도 넣지 않는다 (조명 배치도와 같게)
        key = e.is_a?(Sketchup::ComponentInstance) ? [e.definition, on] : e
        bb = e.definition.bounds
        pts = (0..7).map { |k| wt * bb.corner(k) }
        c = Geom::Point3d.new(pts.sum(&:x) / 8.0, pts.sum(&:y) / 8.0, pts.sum(&:z) / 8.0)
        inside = true
        if ty
          inn = pts.count do |q|
            v = q - eye; f = v % d
            f > 0 && ((v % up) / f).abs <= ty && ((v % rt) / f).abs <= ty * asp
          end
          cv = c - eye; cf = cv % d
          inside = inn >= 1 || (cf > 0 && ((cv % up) / cf).abs <= ty && ((cv % rt) / cf).abs <= ty * asp)          # 화면에 조금이라도 걸쳐 있으면
        end
        next unless inside
        probes = [c] + pts.map { |q| Geom::Point3d.linear_combination(0.6, q, 0.4, c) } + [[0, 1, 2, 3], [4, 5, 6, 7], [0, 1, 4, 5], [2, 3, 6, 7], [0, 2, 4, 6], [1, 3, 5, 7]].map { |ix| q = ix.map { |k| pts[k] }; Geom::Point3d.new(q.sum(&:x) / 4.0, q.sum(&:y) / 4.0, q.sum(&:z) / 4.0) }
        vis = probes.any? do |q|
          v = q - eye
          next false if v.length < 0.01
          if ty          # 화면 안에 들어오는 자리만 본다
            f = v % d
            next false unless f > 0 && ((v % up) / f).abs <= ty && ((v % rt) / f).abs <= ty * asp
          end
          hit = model.raytest([eye, v], true)
          hit && (hit[1] || []).include?(e)
        end
        next unless vis
        dist = [eye.distance(c).to_f, 1.0].max
        res << [on, e, wt, inside, key, pts[0].distance(pts[7]).to_f / dist]          # 점수 = 화면에서 보이는 크기(크기 ÷ 거리)
      end
      res
    rescue StandardError => e
      DabinProposal.log("장면 소스 찾기 오류: #{e.class}: #{e.message}")
      []
    end

    # 한 장면의 아래에 넣을 소스: 화면에 보이는 것 + 화면 밖이어도 그 자리에서 보이는 것(천장의 환풍기 등 — 같은 공간의 다른 장면에 이미 나오는 것은 뺀다)
    # 장면마다 아래에 넣을 소스를 나눈다: 같은 소스가 여러 장면에 보이면, 가장 가깝게(크게) 보이는 장면 하나에만 넣는다.
    #   (거실 장면에 주방이 같이 찍혀도, 주방 장면이 있으면 주방 소스는 주방 쪽에만 나온다)
    #   pages = [[장면 이름, 카메라], …] → { 장면 이름 => [[이름, 물건, 놓인 자리], …] }
    def self.assign_sources(model, pages, asp)
      best = {}          # 물건 하나 → [점수, 장면 이름]
      seenp = {}
      pages.each do |name, cam|
        seenp[name] = scene_sources(model, cam, asp)
        seenp[name].each do |x|
          cur = best[x[1]]
          best[x[1]] = [x[5], name] if cur.nil? || x[5] > cur[0] * 1.05
        end
      end
      out = {}
      pages.each do |name, _cam|
        dup = {}
        out[name] = seenp[name].sort_by { |x| -x[5] }.select do |x|          # 그 장면에 보이는 소스는 다 적는다 (다른 장면에 이미 나왔어도 — 보이는데 목록에 없으면 안 된다)
          next false if dup[x[4]]          # 같은 제품은 한 장면에 한 번만
          dup[x[4]] = true
        end.first(12).map { |x| x[0, 3] }
      end
      out
    rescue StandardError => e
      DabinProposal.log("장면 소스 나누기 오류: #{e.class}: #{e.message}")
      {}
    end

    # 제안서에 넣기로 한(체크된) 장면들 → [[이름, 카메라], …]
    def self.on_pages(model)
      off = (JSON.parse(model.get_attribute(DICT, 'off', '[]').to_s) rescue [])
      model.pages.select { |pg| pg.use_camera? && !off.include?(pg.name.to_s) }.first(30).map { |pg| [pg.name.to_s, pg.camera] }
    end

    def self.zone_sources(model, page_name, _cam = nil, asp = 16.0 / 9.0)
      @assign ||= assign_sources(model, on_pages(model), asp)
      (@assign[page_name.to_s] || []).reject { |on, _, _| on.to_s =~ CEIL_EQUIP }          # (미리 나눠 둔 목록에 남아 있던 것도 거른다)
    end

    # 장면마다 손으로 뺀 소스 이름 { 장면 이름 => [이름, …] }
    def self.fx_off(model)
      h = (JSON.parse(model.get_attribute(DICT, 'fxoff', '{}').to_s) rescue {})
      h.is_a?(Hash) ? h : {}
    end

    # 그 소스만 따로(집 위 허공에 잠깐 복사해서) 보기 좋은 한쪽 각도로 찍는다: 앞쪽 비스듬히 위에서, 천장에 달린 것은 아래에서
    # 물건만 따로 찍을 때: 스타일의 하늘 · 땅을 잠깐 끄고 바탕을 희게 한다 (하늘이 켜져 있으면 투명 배경으로 저장해도 하늘색이 찍힌다). 끝나면 그대로 되돌린다
    def self.plain_bg(model)
      ro = model.rendering_options
      keep = {}
      %w[DrawHorizon DrawGround BackgroundColor].each { |k| keep[k] = ro[k] rescue nil }
      begin
        ro['DrawHorizon'] = false if keep['DrawHorizon']
        ro['DrawGround'] = false if keep['DrawGround']
        ro['BackgroundColor'] = Sketchup::Color.new(255, 255, 255)
        yield
      ensure
        keep.each { |k, v| (ro[k] = v unless v.nil? || ro[k] == v) rescue nil }
      end
    end

    def self.alone_shot(model, view, e, wt, file, eye = nil)
      bbm = Make.visible_bounds(model)
      far = Make.clear_spot(model, Geom::Point3d.new(bbm.max.x + 200_000.0 * MM, bbm.max.y + 200_000.0 * MM, bbm.max.z + 40_000.0 * MM))
      b0 = e.definition.bounds
      c0 = wt * b0.center
      high = c0.z - bbm.min.z > 1900.0 * MM && b0.depth.to_f < 600.0 * MM          # 천장에 달린 것
      # 모든 소스를 같은 각도로: 그 소스의 정면에서, 살짝 위에서 내려다본 모습 (천장에 다는 것만 아래에서 올려다본다)
      fl, below, lay = lib_front(e)
      wx = b0.width.to_f; wy = b0.height.to_f; wz = b0.depth.to_f          # (스케치업의 width = x, height = y, depth = z)
      # 눕혀서 저장된 소스(욕실장 · 샤워수전처럼 벽에 붙는 넓은 면이 소스 안에서 위를 보고 있는 것)는 그 넓은 면 쪽에서 본다
      lying = !(high || below) && (lay || (wz < wx && wz < wy && [wx, wy].max >= 900.0 * MM && e.definition.name.to_s !~ /욕조(?!\s*수전)/))
      if lying
        # 소스 안의 위(+z)가 실제로는 벽에서 방 쪽을 보는 방향 → 그 방향이 정면, 소스 안의 앞(-y)이 실제의 아래쪽
        zf = Geom::Vector3d.new(0, 0, 1).transform(wt)
        if zf.z.abs < 0.5          # 벽에 세워서 붙여 놓은 경우: 방 쪽에서 정면으로, 살짝 위에서
          zf.z = 0; zf.normalize!
          a = zf
          el = 20.0 * Math::PI / 180.0
        else                      # 눕힌 그대로 놓인 경우: 위에서 내려다본다
          a = fl.transform(wt); a.z = 0
          a = Geom::Vector3d.new(0, -1, 0) if a.length < 1.0e-6
          a.normalize!
          el = 62.0 * Math::PI / 180.0
        end
      else
        fl = Geom::Vector3d.new(-1, 0, 0) if fl.y.abs > 0.5 && wy > wx * 1.3          # 욕조처럼 앞뒤로 긴 것은 긴 옆면이 보이게
        fl = Geom::Vector3d.new(0, -1, 0) if fl.x.abs > 0.5 && wx > wy * 1.3
        a = fl.transform(wt); a.z = 0
        a = Geom::Vector3d.new(0, -1, 0) if a.length < 1.0e-6
        a.normalize!
        el = ((high || below) ? -35.0 : 35.0) * Math::PI / 180.0
      end
      v = Geom::Vector3d.new(a.x * Math.cos(el), a.y * Math.cos(el), Math.sin(el))
      cp = nil
      begin
        mv = Geom::Transformation.translation(far - wt.origin)
        cp = Make.tmp_add(model, e.definition, mv * wt)
        cp.material = e.material if e.material
        pts = (0..7).map { |k| mv * (wt * b0.corner(k)) }
        c = Geom::Point3d.new(pts.sum(&:x) / 8.0, pts.sum(&:y) / 8.0, pts.sum(&:z) / 8.0)
        dg = [pts[0].distance(pts[7]).to_f, 30.0 * MM].max
        v.length = dg * 3.0
        eye2 = c.offset(v)
        d = c - eye2; d.normalize!
        upz = d.z.abs > 0.985 ? Geom::Vector3d.new(0, 1, 0) : Z_AXIS          # 거의 곧게 위·아래로 볼 때
        rt = d * upz; rt.normalize!
        up = rt * d; up.normalize!
        th = 0.0; tv = 0.0
        pts.each do |q|
          w = q - eye2; f = w % d
          next if f <= 1.0 * MM
          th = [th, ((w % rt) / f).abs].max
          tv = [tv, ((w % up) / f).abs].max
        end
        cam = Sketchup::Camera.new(eye2, c, upz)
        cam.perspective = true
        cam.fov = [[Math.atan([tv, th / 1.25].max * 1.10) * 2.0 * 180.0 / Math::PI, 2.0].max, 60.0].min          # 사진에 꽉 차게
        view.camera = cam
        plain_bg(model) { view.write_image({ filename: file, width: 520, height: 416, antialias: true, transparent: true, compression: 0.9 }) }
      ensure
        Make.tmp_erase(model, cp)
      end
      File.exist?(file)
    rescue StandardError => e2
      DabinProposal.log("소스 사진 오류: #{e2.class}: #{e2.message}")
      false
    end

    # 소스 사진은 한 번 찍어 둔 것을 다시 쓴다 (같은 소스를 장면마다 다시 찍지 않는다) → 사진 파일 (못 찍으면 nil)
    #   사진이 달라지는 것만 열쇠에 넣는다: 이름 · 재질 · 크기 · 천장에 달렸는지 · 벽에 세웠는지 (어느 장면에서 보는지는 사진과 상관없다)
    #   again 을 주면 그 안에 아직 없는 것은 한 번 새로 찍는다 (새로고침 · 제안서 만들기: 같은 소스는 한 번만)
    def self.fx_cached(model, view, on, fe, wt, again = nil)
      return nil unless fe.respond_to?(:valid?) && fe.valid?
      dir = File.join(File.dirname(__FILE__), '_info', 'zonepv')
      FileUtils.mkdir_p(dir)
      @fx_low = [Time.now, model, Make.visible_bounds(model).min.z] unless @fx_low && @fx_low[1].equal?(model) && Time.now - @fx_low[0] < 20
      b0 = fe.definition.bounds
      high = (wt * b0.center).z - @fx_low[2] > 1900.0 * MM && b0.depth.to_f < 600.0 * MM
      stand = Geom::Vector3d.new(0, 0, 1).transform(wt).z.abs < 0.5
      sig = "#{File.basename(model.path.to_s)}|#{on}|#{fe.definition.name}|#{fe.material ? fe.material.display_name : ''}|#{b0.diagonal.to_f.round(1)}|a11|#{high ? 'h' : 'l'}#{stand ? 'w' : 'f'}"
      key = sig.unpack('U*').inject(7) { |h, ch| (h * 131 + ch) % 2_147_483_647 }.to_s(36)
      ff = File.join(dir, "fx_#{key}.png")
      if !File.exist?(ff) || (again && !again[key])
        alone_shot(model, view, fe, wt, ff)
        again[key] = true if again
      end
      File.exist?(ff) ? ff : nil
    end

    # 장면과 같은 자리에 서서 그 물건만 가까이 당겨 보는 카메라
    def self.zoom_cam(eye, e, wt)
      bb = e.definition.bounds
      pts = (0..7).map { |k| wt * bb.corner(k) }
      c = Geom::Point3d.new(pts.sum(&:x) / 8.0, pts.sum(&:y) / 8.0, pts.sum(&:z) / 8.0)
      d = c - eye
      return nil if d.length < 1.0 * MM
      d.normalize!
      up = d.parallel?(Z_AXIS) ? Geom::Vector3d.new(0, 1, 0) : Z_AXIS
      rt = d * up; rt.normalize!
      u2 = rt * d; u2.normalize!
      ah = 0.0; av = 0.0
      pts.each do |q|
        v = q - eye; f = v % d
        next if f <= 1.0 * MM
        ah = [ah, ((v % rt) / f).abs].max
        av = [av, ((v % u2) / f).abs].max
      end
      tv = [av, ah / 1.25].max * 1.22
      cam = Sketchup::Camera.new(eye, c, up)
      cam.perspective = true
      cam.fov = [[Math.atan(tv) * 2.0 * 180.0 / Math::PI, 4.0].max, 70.0].min
      cam
    end

    def self.lib_names
      return @lib_names if @lib_names && Time.now - @lib_at < 20
      @lib_at = Time.now
      root = File.join(File.dirname(__FILE__), '..', 'dabin_library', 'sources')
      @lib_renamed = begin
        h = JSON.parse(File.read(File.join(root, '_renamed.json'), mode: 'r:UTF-8'))
        h.is_a?(Hash) ? h.map { |k, v| [k.to_s.unicode_normalize(:nfc), v.to_s] }.to_h : {}
      rescue StandardError
        {}
      end
      @lib_names = Dir.glob(File.join(root, '*', '*.skp')).map { |f| File.basename(f, '.skp').unicode_normalize(:nfc) }.uniq
      @lib_names |= @lib_renamed.keys          # 옛 이름으로 넣어 둔 것도 보관함 소스다
      @lib_names
    rescue StandardError
      @lib_names = []
    end

    def self.lib_renamed
      lib_names
      @lib_renamed || {}
    end

    # 장면 아래에 확대해서 보여 줄 소스인가: 소스 보관함에서 넣은 것 · 소스넣기 루비로 넣은 것(조명은 조명 배치도에 따로 나오므로 뺀다)만
    #   → 이름 / 루비가 만든 것(가구·문·젠다이·문턱·사람…)이면 :block (그 안은 더 안 본다) / 그 밖은 nil (묶음일 수 있으니 안을 더 본다)
    def self.obj_name(e, _depth = 0)
      return nil unless e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
      @on ||= {}
      key = [e.definition, e.is_a?(Sketchup::Group) ? e.name.to_s : e.definition.name.to_s]
      return @on[key] if @on.key?(key)
      res = nil
      pr = product(e)
      dn = e.definition.name.to_s.strip.sub(/\s*#\d+\z/, '').strip          # 같은 이름이 이미 있을 때 스케치업이 붙이는 #2 는 뗀다
      src = (e.get_attribute('DabinLibrary', 'src') || e.definition.get_attribute('DabinLibrary', 'src')).to_s
      if pr && pr[0] == '조명' && %w[wall fan].include?(pr[2].to_s) && !pr[1].to_s.empty? && pr[1].to_s !~ NO_NAME
        res = pr[1]                                # 벽에 다는 등(시계 벽등 등)과 실링팬은 장면에 보이는 제품이므로 소스 목록에 적는다
      elsif !src.empty? || (ln = [dn, e.name.to_s.strip].find { |t| !t.empty? && lib_names.include?(t.unicode_normalize(:nfc)) })
        # 소스 보관함에서 넣은 것은 조명·실링팬이라도 그 장면의 소스 목록에 적는다 (장면 = 소스 보관함에서 넣은 것들)
        # 보관함 표시가 없어도 이름이 보관함 제품 이름과 같으면 그 제품이다 — 묶음에 붙인 이름(물건 이름)도 본다 (그룹은 정의 이름이 '그룹951' 같은 것이라)
        res = ln || (dn.empty? || dn =~ NO_NAME ? src.split('/').last.to_s : dn)
        res = lib_renamed[res.to_s.unicode_normalize(:nfc)] || res          # 보관함에서 이름을 바꾼 소스는 새 이름으로 적는다
        res = nil if res.to_s.empty?
      elsif (pr && %w[조명 간접등].include?(pr[0])) || (pr.nil? && generic_light(e))
        res = :block
      elsif (tn = tile_thing(e))
        res = tn
      elsif obj_block?(e) || (pr && %w[조명 문 몰딩 천장 간접등 커튼 가구 가전].include?(pr[0]))
        res = :block
      elsif pr && [e, e.definition].any? { |x| x.attribute_dictionary('DabinLight') }
        res = pr[1] unless pr[1].to_s.empty? || pr[1].to_s =~ NO_NAME
      elsif pr
        res = nil
      elsif e.is_a?(Sketchup::ComponentInstance) && !generic_light(e)
        # 표시가 없는 컴포넌트(예전에 보관함에서 넣은 것 · 직접 가져온 소스)도 넣은 소스로 본다. 직접 그린 그룹은 아니다
        b = e.definition.bounds
        big = [b.width.to_f, b.depth.to_f, b.height.to_f].max / MM
        if big >= 30.0 && big <= 2600.0
          nm = [dn, e.name.to_s.strip].find { |t| !t.empty? && t !~ NO_NAME }
          res = nm || '이름 없는 소스'
          res = nil if nm && nm =~ /벽|바닥|천장|도면|wall|floor|ceiling/i
        end
      end
      @on[key] = res
    rescue StandardError
      nil
    end

    # 소스 보관함에서 넣은 것인가 (보관함 표시가 있거나, 이름이 보관함 제품 이름과 같다)
    def self.lib_item?(e)
      src = (e.get_attribute('DabinLibrary', 'src') || e.definition.get_attribute('DabinLibrary', 'src')).to_s
      return true unless src.empty?
      [e.name.to_s.strip, e.definition.name.to_s.strip.sub(/\s*#\d+\z/, '').strip].any? { |t| !t.empty? && lib_names.include?(t.unicode_normalize(:nfc)) }
    rescue StandardError
      false
    end

    def self.visible(model, view, named = nil, nx = 48, ny = 30)
      w = view.vpwidth; h = view.vpheight
      fin = Hash.new(0); fin_rgb = {}; fin_tile = {}; prod = {}; reuse = {}; total = 0
      glassp = {}
      pos = Hash.new { |hh, k| hh[k] = [] }          # 재사용 항목마다, 그것이 닿은 화면 자리들 (그림 위에 번호를 찍을 자리를 정하려고)
      ny.times do |j|
        nx.times do |i|
          ray = view.pickray((i + 0.5) * w / nx, (j + 0.5) * h / ny)
          uv = [(i + 0.5) / nx, (j + 0.5) / ny]
          hit = model.raytest(ray, true)
          next unless hit
          path = hit[1] || []
          face = path.last
          next unless face.is_a?(Sketchup::Face)
          total += 1
          tr = Geom::Transformation.new
          owner = nil
          got = false
          infurn = false
          path[0...-1].each do |e|
            tr *= e.transformation if e.respond_to?(:transformation)
            if named && !got && (on = obj_name(e))          # 가장 바깥의 소스 하나만 (종류마다 한 번). 루비가 만든 것 안은 안 본다
              if on == :block && (e.get_attribute('DabinFurniture', 'kind') || e.get_attribute('DabinFurniture', 'leg'))
                infurn = true          # 가구 안에 넣은 소스 보관함 제품(수전 · 싱크볼 · 콘센트)은 장면에 보이면 그 장면에도 적는다 → 가구 안은 더 본다
              else
                got = true
                named[[e.definition, on]] ||= [on, e, tr] unless on == :block || (infurn && !lib_item?(e))
              end
            end
            owner ||= (pr = product(e)) ? [e, pr] : nil
          end
          mat = face.material
          path[0...-1].reverse_each { |e| mat ||= e.material if e.respond_to?(:material) }
          # 유리파티션(유리파티션 루비): 그 장면의 마감표에 '유리파티션 | 유리 | 투명 유리 · 블랙 프레임' 한 줄로 적는다
          if (gp = path[0...-1].find { |e| e.is_a?(Sketchup::Group) && e.name.to_s.start_with?('유리파티션') })
            info = (glassp[gp.entityID] ||= begin
              gl = gp.name.to_s.sub('유리파티션', '').strip
              fm = gp.entities.grep(Sketchup::Group).map { |x| x.material }.compact.find { |m| m.display_name.to_s.include?('파티션 프레임') }
              fc = fm ? fm.display_name.to_s[/프레임\s*(\S+)/, 1] : nil
              ["#{gl.empty? ? '' : "#{gl} "}유리#{fc ? " · #{fc} 프레임" : ' · 프레임 없음'}", fm ? [fm.color.red, fm.color.green, fm.color.blue] : [225, 238, 242]]
            end)
            key = ['유리파티션', info[0]]
            fin[key] += 1
            fin_rgb[key] ||= info[1]
            next
          end
          # 거울(거울 루비): 그 장면의 마감표에 '거울 | 거울 | 아치 거울 600 × 1500 · 8T' 한 줄로 적는다
          if (gm = path[0...-1].find { |e| e.is_a?(Sketchup::Group) && e.attribute_dictionary('DabinMirror') })
            lb = gm.get_attribute('DabinMirror', 'label').to_s
            key = ['거울', lb.empty? ? '거울' : lb]
            fin[key] += 1
            fin_rgb[key] ||= [203, 218, 226]
            next
          end
          film = lambda { |m| m && other_finish?(m.display_name.to_s) }
          if owner && owner[1][0] == '가구' && !film.call(mat) && owner[0].respond_to?(:material) && film.call(owner[0].material)
            next          # 필름을 입힌 가구의 속(선반 · 통 안쪽 색): 제품으로도 마감재로도 적지 않는다
          end
          if owner && owner[1][0] == '가구' && film.call(mat)          # 필름을 입힌 가구: 제품(가구)이 아니라 필름 마감으로 적는다
            fn = owner[1][1].to_s.sub(/\s*#\d+\z/, '').sub(/\s*(?:\d+(?:\.\d+)?(?:\s*[×xX+]\s*\d+(?:\.\d+)?)+|\d{3,}(?:\.\d+)?)\s*(?:mm)?\s*\z/, '').strip
            fn = '가구' if fn.empty? || fn =~ NO_NAME
            key = [fn, mat.display_name.to_s]
            fin[key] += 1
            c = mat.color
            fin_rgb[key] ||= [c.red, c.green, c.blue]
            next
          end
          if owner
            prod[owner[0].entityID] = owner[1]
            if mat && %w[문 몰딩].include?(owner[1][0]) && mat.alpha.to_f > 0.98 && mat.display_name.to_s !~ /glass|유리|mirror|거울/i &&
               mat.display_name.to_s !~ /가스켓|gasket|고무|모헤어|rubber/i          # 문 · 중문의 가스켓(고무 패킹) 색은 마감재가 아니다 → 적지 않는다
              jm = [owner[0], (owner[0].respond_to?(:definition) ? owner[0].definition : nil)].compact.any? { |x| x.attribute_dictionary('DabinJungmun') } ||
                   (owner[0].respond_to?(:name) && owner[0].name.to_s.include?('중문'))
              bb = !jm && owner[1][0] == '몰딩' && path[0...-1].any? { |x| x.respond_to?(:get_attribute) && (x.get_attribute('DabinBaseboard', 'base') || x.get_attribute('DabinBaseboard', 'run').to_s == 'base' || x.name.to_s.include?('걸레받이')) }
              dn = owner[0].respond_to?(:name) ? owner[0].name.to_s : ''
              dlab = owner[1][0] == '문' ? (dn.include?('현관') ? '현관문' : (dn.include?('방화') ? '방화문' : '문')) : owner[1][0]          # 현관문 · 방화문은 그 이름으로 적는다
              key = [(jm ? '중문' : (bb ? '걸레받이' : dlab)), mat.display_name.to_s]          # 중문 루비로 만든 것은 '중문', 걸레받이 루비의 걸레받이는 '걸레받이'로 적는다
              fin[key] += 1
              pos[[:f, key[0], key[1]]] << uv if reuse_mat?(mat) || skip_mat?(mat) || work_mat?(mat)
              c = mat.color
              fin_rgb[key] ||= [c.red, c.green, c.blue]
            elsif reuse_mat?(mat)                  # 재사용 재질을 입힌 가구·제품: 그 이름으로 재사용 목록에
              rn = owner[1][1].to_s.gsub('재사용', '').strip
              rn = owner[1][0].to_s if rn.empty? || rn =~ NO_NAME
              (reuse[rn] = true; pos[[:n, rn]] << uv) unless rn.empty?
            end
            next
          end
          next unless mat
          next if mat.alpha.to_f <= 0.98 || mat.display_name.to_s =~ /glass|유리|mirror|거울/i          # 유리 · 거울은 마감재가 아니다
          tile = path[0...-1].any? { |e| e.respond_to?(:attribute_dictionaries) && (ds = e.attribute_dictionaries) && ds.any? { |dd| dd.name.to_s =~ /\A(DABIN_TileFinish_|TileEntry_|DABIN_JoinedFinish_)/ } }
          if path[0...-1].any? { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && (obj_name(e).is_a?(String) || fin_skip?(e)) }          # 넣은 소스 · 창호 · 사람 안의 면
            if reuse_mat?(mat) && (src_e = path[0...-1].find { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && obj_name(e).is_a?(String) })
              pos[[:n, obj_name(src_e)]] << uv
              reuse[obj_name(src_e)] = true          # 재사용 재질을 입힌 소스: 그 이름으로 재사용 목록에
              next
            end
            # 샤시에 마감재(필름 등)를 입혀 둔 면은 '샤시' 마감으로 적는다. 샤시 소스가 원래 가진 색은 적지 않는다
            sash = path[0...-1].any? { |e| e.respond_to?(:attribute_dictionaries) && [e, (e.respond_to?(:definition) ? e.definition : nil)].compact.any? { |x| (ds = x.attribute_dictionaries) && ds.any? { |d| d.name.to_s.start_with?('DabinSash') } } || [(e.respond_to?(:name) ? e.name.to_s : ''), (e.respond_to?(:definition) ? e.definition.name.to_s : '')].any? { |t| t =~ /샤시|샷시|창호|sash/i } }
            if sash && %w[필름 페인트 재사용].include?(DabinProposal.finish(mat.display_name.to_s)[0].to_s)
              key = ['샤시', mat.display_name.to_s]
              fin[key] += 1
              pos[[:f, key[0], key[1]]] << uv if reuse_mat?(mat) || skip_mat?(mat) || work_mat?(mat)
              c = mat.color
              fin_rgb[key] ||= [c.red, c.green, c.blue]
            end
            next
          end
          if reuse_mat?(mat)                        # 재사용 재질을 입힌, 이름 있는 물건(직접 그린 기존 장 등): 면(벽·바닥)이 아니라 그 이름으로 적는다
            te = path[0...-1].find { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
            if te
              tb = te.definition.bounds
              tn = [te.name.to_s, te.definition.name.to_s].map { |t| t.gsub('재사용', '').sub(/\s*#\d+\z/, '').strip }.find { |t| !t.empty? && t !~ NO_NAME }
              if tn && tn !~ /\A(바닥|벽|벽체|천장|천정|floor|wall|ceiling)[\s_\-\d]*\z/i && [tb.width.to_f, tb.depth.to_f, tb.height.to_f].max / MM <= 4000.0      # (이름이 그냥 '바닥'·'벽'인 묶음은 물건이 아니라 면으로 적는다)
                reuse[tn] = true
                pos[[:n, tn]] << uv
                next
              end
            end
          end
          nw = face.normal.transform(tr)
          len = nw.length.to_f
          next if len < 1.0e-9
          z = nw.z.to_f / len
          # 광선 쪽을 보는 면이 바닥인지 천장인지: 위를 보는 면에 위에서 닿으면 바닥, 아래를 보는 면에 아래에서 닿으면 천장
          surf = if z.abs < 0.5 then '벽'
                 else ray[1].z < 0 ? '바닥' : '천장'
                 end
          # 타일 루비가 만든 인조대리석: 젠다이 위 상판('인조대리석 상판 | 20T' 묶음)은 '젠다이', 욕실 문턱('욕실 문턱' 묶음)은 '욕실 문턱' 한 줄로 적는다 (윗면 · 앞면을 바닥 · 벽으로 나눠 적지 않는다)
          path[0...-1].each do |e|
            next unless e.is_a?(Sketchup::Group)
            gnm = e.name.to_s
            if gnm.include?('인조대리석 상판') then surf = '젠다이'
            elsif gnm.include?('욕실 문턱') then surf = '욕실 문턱'
            end
          end
          # 목공으로 세운 벽(가벽 · 반매립 벽)의 윗면 · 밑면은 바닥 · 천장이 아니라 그 벽의 일부다 → '벽'으로 적는다 (낮은 가벽의 윗면이 '바닥'으로 적히지 않게)
          if surf == '바닥' || surf == '천장'
            wood = (face.layer && face.layer.name.to_s == '목공') ||
                   path[0...-1].any? { |e| (e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)) && (e.attribute_dictionary('DabinWoodwork') || (e.layer && e.layer.name.to_s == '목공')) }
            surf = '벽' if wood
          end
          key = [surf, mat.display_name.to_s]
          fin[key] += 1
          pos[[:f, key[0], key[1]]] << uv if reuse_mat?(mat) || skip_mat?(mat) || work_mat?(mat)
          fin_tile[key] = true if tile
          c = mat.color
          fin_rgb[key] ||= [c.red, c.green, c.blue]
        end
      end
      { fin: fin, rgb: fin_rgb, tile: fin_tile, prod: prod.values, reuse: reuse.keys, total: total, pos: pos }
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
  # 포인트 설명: 모델의 한 곳을 찍고 설명을 적어 둔다 → 제안서에서 그곳이 보이는 장면 쪽에 작은 확대 캡처와 설명이 들어간다
  #   모델에는 아무것도 그려 넣지 않는다 (적어 두기만 한다). 찍은 자리와, 찍을 때 보던 방향을 기억한다
  # ------------------------------------------------------------------
  module Tags
    def self.list(model)
      a = JSON.parse(model.get_attribute(DICT, 'tags', '[]').to_s)
      a.is_a?(Array) ? a.select { |t| t.is_a?(Hash) && t['p'].is_a?(Array) && t['p'].size == 3 } : []
    rescue StandardError
      []
    end

    def self.save(model, list)
      model.set_attribute(DICT, 'tags', list.to_json)
      Panel.tags_changed
    end

    def self.pt(a)
      Geom::Point3d.new(a[0].to_f, a[1].to_f, a[2].to_f)
    end

    # 가구에 단 설명이 어느 가구 것인가: 실제로 클릭한 것이 가구면 그 가구, 아니면 버튼을 누른 가구
    def self.owner(model, t, fpids = nil)
      return nil unless t['furn']
      pid = t['pid']
      return t['furn'] unless pid
      return (fpids.include?(pid) ? pid : t['furn']) if fpids
      e = model.find_entity_by_persistent_id(pid)
      e && e.valid? && e.get_attribute('DabinFurniture', 'kind') ? pid : t['furn']
    rescue StandardError
      t['furn']
    end

    # 가구 쪽에만 넣을 설명인가: 가구 줄의 버튼으로 단 설명이라도, 그 가구가 필름 등을 입힌 기존 가구라서 가구 쪽이 없으면 장면 쪽에 적는다
    def self.furn_only?(model, t)
      return false unless t['furn']
      e = model.find_entity_by_persistent_id(owner(model, t).to_i)
      return true unless e && e.valid? && e.respond_to?(:definition)
      m = e.material || Read.part_mat(e.definition.entities, /\A(?!.*(옆판|틈|찬넬|따냄|뒷판|선반)).*(문|서랍|도어)/, nil)
      !(m && Read.other_finish?(m.display_name.to_s))
    rescue StandardError
      true
    end

    # 지금 화면(16:9 로 찍을 때)에서 이 설명 자리가 보이는가 → 보이면 [가로 0..1, 세로 0..1]
    def self.seen(model, view, tag)
      cam = view.camera
      p = pt(tag['p'])
      v = p - cam.eye
      return nil if v.length.to_f < 1.0 || (v % cam.direction) <= 0
      w = view.vpwidth.to_f; h = view.vpheight.to_f
      sc = view.screen_coords(p)
      fx = (sc.x - w / 2.0) / (h * 16.0 / 9.0) + 0.5
      fy = sc.y / h
      return nil if fx < 0.02 || fx > 0.98 || fy < 0.02 || fy > 0.98
      hit = model.raytest([cam.eye, v], true)
      ok = hit.nil? || cam.eye.distance(hit[0]).to_f >= v.length.to_f - 60.0 * MM ||
           (tag['pid'] && (hit[1] || []).any? { |e| e.respond_to?(:persistent_id) && e.persistent_id == tag['pid'] })   # 같은 가구 안쪽이면 문에 가려도 그 장면 것으로 본다
      ok ? [fx.round(4), fy.round(4)] : nil
    end

    # 장면을 바꾸지 않고, 그 장면의 카메라로 계산만 해서 보이는지 본다 (설정창 미리보기용) → [가로 0..1, 세로 0..1]
    def self.seen_from(model, cam, tag)
      p = pt(tag['p'])
      v = p - cam.eye
      d = cam.direction; r = d * cam.up; r.normalize!; u = r * d
      z = v % d
      return nil if v.length.to_f < 1.0 || z <= 0
      half = cam.perspective? ? z * Math.tan(cam.fov.to_f * Math::PI / 360.0) : cam.height.to_f / 2.0
      return nil if half <= 0
      fx = 0.5 + (v % r) / (2.0 * half * 16.0 / 9.0)
      fy = 0.5 - (v % u) / (2.0 * half)
      return nil if fx < 0.02 || fx > 0.98 || fy < 0.02 || fy > 0.98
      hit = model.raytest([cam.eye, v], true)
      ok = hit.nil? || cam.eye.distance(hit[0]).to_f >= v.length.to_f - 60.0 * MM ||
           (tag['pid'] && (hit[1] || []).any? { |e| e.respond_to?(:persistent_id) && e.persistent_id == tag['pid'] })
      ok ? [fx.round(4), fy.round(4)] : nil
    rescue StandardError
      nil
    end

    # 미리보기용: 설명마다 글과, 보이는 장면들 [{ z: 장면 이름, x:, y: }]
    def self.for_preview(model)
      list(model).map do |t|
        at = []
        own = t['zone'].to_s.empty? ? nil : model.pages.find { |pg| pg.name.to_s == t['zone'].to_s }
        if furn_only?(model, t)          # 가구에 단 설명: 그 가구 쪽에만 들어간다
          at = []
        elsif own          # 장면을 골라서 단 설명은 그 장면에만 붙는다 (사진에 안 보이면 번호만 안 찍힌다)
          xy = own.use_camera? ? seen_from(model, own.camera, t) : nil
          at << { 'z' => own.name.to_s, 'x' => (xy ? xy[0] : nil), 'y' => (xy ? xy[1] : nil) }
        else
          model.pages.each do |pg|
            next unless pg.use_camera?
            xy = seen_from(model, pg.camera, t)
            at << { 'z' => pg.name.to_s, 'x' => xy[0], 'y' => xy[1] } if xy
          end
        end
        f = t['id'] ? shot_path(t) : nil
        img = f && File.exist?(f) ? 'file:///' + f.tr('\\', '/').gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23') + "?#{File.mtime(f).to_i}" : nil
        { 'text' => t['text'].to_s, 'at' => at, 'img' => img, 'furn' => (furn_only?(model, t) ? owner(model, t) : nil) }
      end
    rescue StandardError => e
      DabinProposal.log("설명 미리보기 오류: #{e.class}: #{e.message}")
      []
    end

    # 미리보기에 보여 줄 확대 사진: 설명을 달 때 한 장 찍어 루비 폴더에 둔다 (제안서를 만들 때는 그때 모델 그대로 새로 찍는다)
    def self.shot_path(tag)
      File.join(File.dirname(__FILE__), '_info', 'tagshots', "#{tag['id']}_2.jpg")
    end

    def self.snap(model, tag)
      return                                       # 확대 사진은 이제 쓰지 않는다 (장면에 번호 + 오른쪽 목록)
      return unless tag['id']
      return if Read.reuse_word?(tag['text'].to_s)          # 재사용은 확대 사진이 필요 없다
      view = model.active_view
      f = shot_path(tag)
      FileUtils.mkdir_p(File.dirname(f))
      c = view.camera
      keep = [c.eye, c.target, c.up, c.perspective?, (c.perspective? ? c.fov : nil), (c.perspective? ? nil : c.height)]
      begin
        view.camera = camera(tag, model)
        view.write_image({ filename: f, width: 660, height: 440, antialias: true, compression: 0.85 })
      ensure
        e, t, u, per, fov, hgt = keep
        back = Sketchup::Camera.new(e, t, u)
        back.perspective = per
        per ? (back.fov = fov if fov) : (back.height = hgt if hgt)
        view.camera = back
      end
    rescue StandardError => e
      DabinProposal.log("확대 사진 오류: #{e.class}: #{e.message}")
    end

    # 번호(id)가 없는 옛 설명에 번호를 붙이고, 확대 사진이 없는 것은 찍어 둔다 (설정창을 열 때)
    def self.ensure_shots(model)
      l = list(model)
      changed = false
      l.each do |t|
        next if t['id']
        t['id'] = "t#{Time.now.to_i.to_s(36)}#{rand(36**4).to_s(36)}"
        changed = true
      end
      model.set_attribute(DICT, 'tags', l.to_json) if changed
      l.each { |t| snap(model, t) unless t['furn'] || File.exist?(shot_path(t)) || Read.reuse_word?(t['text'].to_s) }
    rescue StandardError => e
      DabinProposal.log("확대 사진 준비 오류: #{e.class}: #{e.message}")
    end

    # 확대 캡처용 카메라: 찍을 때 보던 방향 그대로, 가까이 다가가서 본다
    #   큰 물건(실링팬·가구 등)은 물건이 다 들어오게 덜 다가간다
    def self.camera(tag, model = nil)
      p = pt(tag['p'])
      big = 0.0
      if model && tag['pid']
        ent = model.find_entity_by_persistent_id(tag['pid']) rescue nil
        big = ent.bounds.diagonal.to_f if ent && ent.respond_to?(:bounds) && ent.valid?
        big = 0.0 if big > 3500.0 * MM          # 벽·바닥처럼 아주 큰 것은 물건으로 보지 않는다
      end
      e = tag['e'].is_a?(Array) ? pt(tag['e']) : p.offset(Geom::Vector3d.new(1, -1, 0.4), 900.0 * MM)
      v = p - e
      v = Geom::Vector3d.new(-1, 1, -0.4) if v.length.to_f < 1.0
      dist = [[v.length.to_f, 450.0 * MM].max, [1100.0 * MM, big * 1.5].max].min
      v.length = dist
      up = v.parallel?(Z_AXIS) ? Y_AXIS : Z_AXIS
      cam = Sketchup::Camera.new(p - v, p, up)
      cam.perspective = true
      cam.fov = 42.0
      cam
    end
  end

  # 장면 저장: 바닥을 한 번 클릭(서는 자리 a), 바라볼 쪽 바닥을 한 번 클릭(b)하고 Enter → 이름을 묻고 그 방향 한 장('거실 1')을 저장한다.
  #   Enter 전에 처음 선 쪽을 한 번 더 클릭(세 번 클릭)하고 Enter → 반대편 한 장('거실 1-2' = b 에 서서 그쪽을 봄)까지 두 장을 저장한다.
  #   제안서에서 '-2' 는 앞 장면 쪽의 왼쪽 아래에 작게 들어간다. 같은 이름을 또 쓰면 '거실 2' · '거실 2-2' …
  #   눈높이 1200 · 시야 70도 · 저장할 때 천장은 켜고, 지금 스타일(프로필 굵기 등 고쳐 둔 것)은 그대로 스타일에 저장한다
  class SceneTool
    EYE_H = 1200.0
    FOV = 70.0
    FOV_MAX = 82.0           # 좁은 곳에서 넓힐 수 있는 가장 큰 시야각 (이보다 넓으면 화면 가장자리가 심하게 늘어진다)
    TIGHT = 2500.0 unless const_defined?(:TIGHT)            # 이보다 좁으면(앞 거리 또는 폭) 아주 좁은 곳으로 본다
    FOV_TIGHT = 100.0 unless const_defined?(:FOV_TIGHT)     # 아주 좁은 곳의 시야각
    @@cursor = nil unless defined?(@@cursor)
    @@last = '' unless defined?(@@last)

    def activate
      @ip = Sketchup::InputPoint.new
      @pts = []
      unless @@cursor
        f = File.join(File.dirname(__FILE__), 'scene_cursor.png')
        @@cursor = UI.create_cursor(f, 1, 1) if File.exist?(f)
      end
      say
      Sketchup.active_model.active_view.invalidate
    end

    def say
      n = (@pts || []).size
      Sketchup.status_text = if n >= 3 then '장면 저장: Enter = 두 장 저장 (앞 사진 + 반대편 사진) · Esc = 처음부터'
                             elsif n == 2 then '장면 저장: Enter = 이 방향 한 장 저장 · 처음 선 쪽을 한 번 더 클릭하면 반대편까지 두 장 · Esc = 처음부터'
                             elsif n == 1 then '장면 저장: 바라볼 쪽 바닥을 클릭하세요 (Esc = 처음부터)'
                             else '장면 저장: 서 있을 자리의 바닥을 클릭하세요 (스페이스 = 끝내기)'
                             end
    end

    def deactivate(view); view.invalidate; end
    def resume(view); say; view.invalidate; end
    def onSetCursor; UI.set_cursor(@@cursor) if @@cursor; end

    def onCancel(_reason, view)
      @pts = []
      say
      view.invalidate
    end

    def onKeyDown(key, _repeat, _flags, view)
      view.model.select_tool(nil) if key == 32          # 스페이스: 기본 선택 도구로 (알림창 없이)
    end

    def onMouseMove(_flags, x, y, view)
      @ip.pick(view, x, y)
      view.invalidate
    end

    # 클릭: ① 서 있을 자리(a) ② 바라볼 쪽(b) ③ (두 장을 찍을 때만) 반대편에서 바라볼 쪽 = 처음 선 쪽. 저장은 Enter 를 눌러야 한다
    def onLButtonDown(_flags, x, y, view)
      @ip.pick(view, x, y)
      return unless @ip.valid?
      p = @ip.position
      @pts ||= []
      last = @pts.last
      if last && @pts.size < 3 && Math.hypot(p.x - last.x, p.y - last.y) < 100.0 * MM      # 같은 자리를 또 찍음: 볼 방향이 없다
        return
      end
      if @pts.size >= 3 then @pts[2] = p          # 셋째 자리를 다시 고른다
      else @pts << p
      end
      say
      view.invalidate
    end

    # Enter: 두 번 클릭했으면 그 방향 한 장, 세 번 클릭했으면 반대편까지 두 장을 저장한다
    def onReturn(view)
      pts = @pts || []
      return if pts.size < 2
      r = UI.inputbox(['공간 이름'], [@@last], '장면 저장')
      name = r ? r[0].to_s.strip : ''
      unless name.empty?
        @@last = name
        n = 1
        n += 1 while view.model.pages.any? { |pg| pg.name.to_s == "#{name} #{n}" }
        # 저장하고 나서도 보던 화면 그대로 있게: 지금 카메라를 적어 두었다가 저장 뒤에 되돌린다 (저장한 장면 속으로 들어가지 않는다)
        c0 = view.camera
        keep = [c0.eye, c0.target, c0.up, c0.perspective?, (c0.perspective? ? c0.fov : nil), (c0.perspective? ? nil : c0.height)]
        ok = save(view, pts[0], pts[1], "#{name} #{n}", name)
        ok2 = ok && pts.size >= 3 ? save(view, pts[1], pts[2], "#{name} #{n}-2", name) : false
        begin
          e0, t0, u0, per, fov0, hgt0 = keep
          back = Sketchup::Camera.new(e0, t0, u0)
          back.perspective = per
          per ? (back.fov = fov0 if fov0) : (back.height = hgt0 if hgt0)
          view.camera = back
        rescue StandardError => er
          DabinProposal.log("장면 저장 뒤 화면 되돌리기 오류: #{er.class}: #{er.message}")
        end
        # 저장 직후 스케치업이 화면을 방금 저장한 장면(넓은 시야각)으로 다시 넘겨 버리는 경우가 있어, 잠깐 뒤에 한 번 더 본다:
        #   화면이 저장한 장면에 가 있거나 시야각만 장면 것으로 남아 있으면 저장 전 화면으로 되돌린다 (그사이 직접 화면을 움직였으면 건드리지 않는다)
        if ok
          snames = ["#{name} #{n}", "#{name} #{n}-2"]
          UI.start_timer(0.6, false) do
            begin
              e0, t0, u0, per, fov0, hgt0 = keep
              c = view.camera
              at_scene = snames.map { |q| view.model.pages[q] }.compact.any? { |pg| pg.camera.eye.distance(c.eye).to_f < 1.0 * MM }
              fov_left = per && c.perspective? && fov0 && (c.fov.to_f - fov0.to_f).abs > 0.2 && c.eye.distance(e0).to_f < 1.0 * MM
              DabinProposal.log("장면 저장 뒤 화면: 시야각 #{c.perspective? ? c.fov.round(1) : '-'} (저장 전 #{fov0 ? fov0.round(1) : '-'})#{at_scene ? ' · 장면에 가 있음' : ''}#{fov_left ? ' · 시야각만 남음' : ''}")
              if at_scene || fov_left
                back = Sketchup::Camera.new(e0, t0, u0)
                back.perspective = per
                per ? (back.fov = fov0 if fov0) : (back.height = hgt0 if hgt0)
                view.camera = back
                view.invalidate
              end
            rescue StandardError => er
              DabinProposal.log("장면 저장 뒤 화면 다시 보기 오류: #{er.class}: #{er.message}")
            end
          end
        end
        @pts = []
        say
        Sketchup.status_text = ok2 ? "장면 저장: '#{name} #{n}' · '#{name} #{n}-2' 두 장을 저장했습니다." : "장면 저장: '#{name} #{n}' 한 장을 저장했습니다." if ok
      end
      view.invalidate
    end

    # 장면 한 장 저장: from 에 서서 to 쪽을 본다
    # 카메라 자리와 시야각 → [눈, 보는 곳, 시야각]
    #   좁은 곳(욕실 · 현관처럼 앞 벽이 3m 안이거나 폭이 2.2m 안)에서는 화면에 다 들어오게:
    #   ① 같은 공간 안에서 뒤 벽 가까이까지 물러서고  ② 그래도 앞이 가까우면 시야각을 넓힌다 (FOV_MAX 까지)
    def frame(model, from, to)
      z = from.z.to_f + EYE_H * MM
      eye = Geom::Point3d.new(from.x, from.y, z)
      tgt = Geom::Point3d.new(to.x, to.y, z)
      dir = tgt - eye
      return [eye, tgt, FOV] if dir.length.to_f < 1.0 * MM
      dir.normalize!
      left = Geom::Vector3d.new(-dir.y, dir.x, 0)
      ray = lambda { |p, v| (h = model.raytest([p, v], true)) ? p.distance(h[0]).to_f / MM : nil }
      wid = lambda { |p| (l = ray.call(p, left)) && (r = ray.call(p, left.reverse)) ? l + r : nil }
      ahead = ray.call(eye, dir)
      width = wid.call(eye)
      return [eye, tgt, FOV] unless (ahead && ahead < 3000.0) || (width && width < 2200.0)
      moved = 0.0
      15.times do          # 100mm 씩 물러서 본다: 뒤 벽에 닿기 전까지, 그리고 폭이 그대로인 동안(문 밖으로 나가지 않게)
        back = ray.call(eye, dir.reverse)
        break unless back && back > 250.0
        nx = eye.offset(dir.reverse, 100.0 * MM)
        w2 = wid.call(nx)
        break if width && (w2.nil? || w2 < width * 0.8 || w2 > width * 1.5)
        eye = nx
        moved += 100.0
      end
      ahead += moved if ahead
      # 시야각: 물러선 뒤에도 앞이 가까울수록 넓힌다 (앞 3m 이면 그대로 70, 1.5m 이하면 FOV_MAX)
      fov = FOV
      if ahead
        t = [[(3000.0 - ahead) / 1500.0, 0.0].max, 1.0].min
        fov = FOV + (FOV_MAX - FOV) * t
      end
      # 아주 좁은 곳(욕실 · 현관 등): 물러선 뒤에도 앞이 2500 안 되면 시야각을 100 으로 넓혀 한 장에 다 담는다.
      #   앞이 2500 이상 트인 곳은 폭이 좁아도(복도 · 가구 옆) 원래대로 둔다
      fov = FOV_TIGHT if ahead && ahead < TIGHT
      DabinProposal.log("장면 저장: 좁은 곳 — 앞 #{ahead ? ahead.round : '?'} · 폭 #{width ? width.round : '?'} · 뒤로 #{moved.round} · 시야각 #{fov.round}")
      [eye, tgt, fov]
    rescue StandardError => e
      DabinProposal.log("장면 자리 잡기 오류: #{e.class}: #{e.message}")
      z = from.z.to_f + EYE_H * MM
      [Geom::Point3d.new(from.x, from.y, z), Geom::Point3d.new(to.x, to.y, z), FOV]
    end

    def save(view, from, to, nm, name)
      model = view.model
      model.start_operation('장면 저장', true)
      # 지금 화면의 스타일 설정(프로필 굵기 등)을 스타일에 저장해 둔다 → 장면으로 넘어가도 고쳐 둔 설정이 예전 값으로 돌아가지 않는다
      begin
        model.styles.update_selected_style
      rescue StandardError
        nil
      end
      # 장면에는 천장이 닫혀 있어야 한다: 꺼 둔 천장 태그와 숨겨 둔 천장을 켜고 저장한다
      #   (저장이 끝나면 천장은 저장 전 상태로 되돌린다 — 천장을 끄고 작업하던 화면 그대로)
      offl = model.layers.select { |l| !l.visible? && l.name.to_s.include?('천장') }
      offg = model.entities.grep(Sketchup::Group).select do |g|
        g.hidden? && (g.name.to_s.include?('천장') || %w[ceil].include?(g.get_attribute('DabinSlab', 'slab').to_s) || g.get_attribute('DabinSlab', 'bundle').to_s == 'ceil')
      end
      offl.each { |l| l.visible = true }
      offg.each { |g| g.hidden = false }
      begin
        eye, tgt, fov = frame(model, from, to)
        cam = Sketchup::Camera.new(eye, tgt, Geom::Vector3d.new(0, 0, 1))
        cam.perspective = true
        cam.fov = fov
        view.camera = cam
        model.pages.add(nm)
      end
      offl.each { |l| l.visible = false if l.valid? }
      offg.each { |g| g.hidden = true if g.valid? }
      model.commit_operation
      true
    rescue StandardError => e
      model.abort_operation
      DabinProposal.log("장면 저장 오류: #{e.class}: #{e.message}")
      false
    end

    def draw(view)
      @ip.draw(view) if @ip && @ip.valid? && @ip.display?
      pts = @pts || []
      return if pts.empty?
      col = Sketchup::Color.new(232, 83, 43)
      view.line_width = 2
      view.drawing_color = col
      view.draw_points(pts, 10, 2, col)
      view.draw(GL_LINES, [pts[0], pts[1]]) if pts.size >= 2          # 앞 사진: a 에서 b 쪽
      view.draw(GL_LINES, [pts[1], pts[2]]) if pts.size >= 3          # 반대편 사진: b 에서 그쪽
      view.draw(GL_LINES, [pts.last, @ip.position]) if pts.size < 3 && @ip && @ip.valid?
    end
  end

  class TagTool
    @@cursor = nil unless defined?(@@cursor)

    def initialize(zone = nil, furn = nil)
      @zone = zone          # 장면 이름: 그 장면 밑에 붙일 설명을 다는 중이면
      @furn = furn          # 가구(persistent_id): 그 가구 쪽에 넣을 설명을 다는 중이면
    end

    def activate
      @ip = Sketchup::InputPoint.new
      unless @@cursor
        f = File.join(File.dirname(__FILE__), 'tag_cursor.png')
        @@cursor = UI.create_cursor(f, 1, 1) if File.exist?(f)
      end
      Sketchup.status_text = "설명 달기#{@zone ? " (장면 '#{@zone}')" : ''}: 설명을 달 곳을 클릭하세요" + ' · 이미 단 번호를 클릭하면 고치기(내용을 비우면 지움) · 스페이스 = 끝'
      Sketchup.active_model.active_view.invalidate
    end

    def deactivate(view)
      view.invalidate
    end

    def resume(view)
      view.invalidate
    end

    def onSetCursor
      UI.set_cursor(@@cursor) if @@cursor
    end

    def onMouseMove(_flags, x, y, view)
      @ip.pick(view, x, y)
      view.invalidate
    end

    def near(view, x, y)
      DabinProposal::Tags.list(view.model).each_with_index do |t, i|
        sc = view.screen_coords(DabinProposal::Tags.pt(t['p']))
        return i if (sc.x - x).abs < 14 && (sc.y - y).abs < 14
      end
      nil
    end

    def onLButtonDown(_flags, x, y, view)
      model = view.model
      list = DabinProposal::Tags.list(model)
      i = near(view, x, y)
      if i
        r = UI.inputbox(['설명'], [list[i]['text'].to_s], "설명 #{i + 1} 고치기 (비우면 지워집니다)")
        return unless r
        r[0].to_s.strip.empty? ? list.delete_at(i) : list[i]['text'] = r[0].to_s.strip[0, 200]
      else
        @ip.pick(view, x, y)
        return unless @ip.valid?
        p = @ip.position
        ph = view.pick_helper
        ph.do_pick(x, y)
        top = (ph.path_at(0) || []).first
        # 가구에 다는 설명은 실제로 클릭한 그 가구에 붙인다 (설정창을 연 뒤에 가구를 고쳐서 번호가 바뀌었어도 맞게)
        fhit = (ph.path_at(0) || []).find { |x| x.respond_to?(:get_attribute) && x.respond_to?(:persistent_id) && x.get_attribute('DabinFurniture', 'kind') }
        r = UI.inputbox(['설명'], [''], '설명 달기')
        return unless r && !r[0].to_s.strip.empty?
        list << { 'id' => "t#{Time.now.to_i.to_s(36)}#{rand(36**4).to_s(36)}", 'p' => p.to_a.map(&:to_f), 'e' => view.camera.eye.to_a.map(&:to_f), 'text' => r[0].to_s.strip[0, 200], 'zone' => @zone, 'furn' => (@furn && fhit ? fhit.persistent_id : @furn),
                  'pid' => (top.respond_to?(:persistent_id) && (top.is_a?(Sketchup::Group) || top.is_a?(Sketchup::ComponentInstance)) ? top.persistent_id : nil) }
        DabinProposal::Tags.snap(model, list.last) unless @furn
      end
      DabinProposal::Tags.save(model, list)
      view.invalidate
    rescue StandardError => e
      DabinProposal.log("설명 달기 오류: #{e.class}: #{e.message}")
    end

    def getExtents
      bb = Geom::BoundingBox.new
      DabinProposal::Tags.list(Sketchup.active_model).each { |t| bb.add(DabinProposal::Tags.pt(t['p'])) }
      bb
    end

    def draw(view)
      DabinProposal::Tags.list(view.model).each_with_index do |t, i|
        sc = view.screen_coords(DabinProposal::Tags.pt(t['p']))
        c = (0...16).map { |k| a = k * Math::PI / 8; Geom::Point3d.new(sc.x + 11 * Math.cos(a), sc.y + 11 * Math.sin(a), 0) }
        view.drawing_color = Sketchup::Color.new(232, 83, 43)
        view.draw2d(GL_POLYGON, c)
        view.drawing_color = Sketchup::Color.new(255, 255, 255)
        view.line_width = 2
        view.draw2d(GL_LINE_LOOP, c)
        view.draw_text(Geom::Point3d.new(sc.x - (i >= 9 ? 8 : 4), sc.y - 9, 0), (i + 1).to_s, color: Sketchup::Color.new(255, 255, 255), size: 10, bold: true)
        view.draw_text(Geom::Point3d.new(sc.x + 15, sc.y - 9, 0), t['text'].to_s[0, 24], color: Sketchup::Color.new(194, 68, 31), size: 10)
      end
      @ip.draw(view) if @ip && @ip.valid? && @ip.display?
    rescue StandardError => e
      DabinProposal.log("설명 그리기 오류: #{e.class}: #{e.message}")
    end
  end

  # ------------------------------------------------------------------
  # 캡처 + 자료 모으기
  # ------------------------------------------------------------------
  module Make
    def self.tag_count; @tag_count || [0, 0]; end
    def self.light_shots; @light_shots || {}; end
    def self.furn_shots; @furn_shots || {}; end
    def self.zone_made; @zone_made || {}; end
    # 사진을 찍으려고 잠깐 놓는 복사본은 되돌리기(Ctrl+Z) 기록에 따로 남지 않게 놓고 지운다.
    #   (따로 남으면 되돌리기를 누를 때 지워 둔 복사본이 집 옆·먼 허공에 되살아난다)
    #   혹시 남은 것은 표시(TMP)를 보고 다음에 사진을 찍기 전에 치운다.
    TMP = 'DabinProposalTmp'.freeze
    def self.tmp_add(model, defn, tr)
      model.start_operation('제안서 사진', true, false, true)
      c = model.entities.add_instance(defn, tr)
      c.set_attribute(TMP, 't', 1)
      model.commit_operation
      c
    end

    def self.tmp_erase(model, list)
      l = (list.is_a?(Array) ? list : [list]).select { |x| x && x.valid? }
      return if l.empty?
      model.start_operation('제안서 사진', true, false, true)
      model.entities.erase_entities(l)
      model.commit_operation
    end

    # 따로 찍을 빈 자리: p 둘레 60m 안에 다른 것이 있으면(전에 남은 복사본 등) 옆으로 더 옮긴다 — 사진에 딴 물건이 같이 찍히지 않게
    def self.clear_spot(model, p)
      boxes = model.entities.select { |x| (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) && !x.get_attribute(TMP, 't') }.map { |x| x.bounds.center }
      8.times do
        break unless boxes.any? { |c| c.distance(p).to_f < 60_000.0 * MM }
        p = Geom::Point3d.new(p.x + 120_000.0 * MM, p.y, p.z)
      end
      p
    rescue StandardError
      p
    end

    def self.tmp_sweep(model)
      l = model.entities.select { |x| (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) && x.get_attribute(TMP, 't') }
      return if l.empty?
      tmp_erase(model, l)
      DabinProposal.log("남아 있던 사진용 복사본 #{l.size}개를 치움")
    rescue StandardError => e
      DabinProposal.log("복사본 치우기 오류: #{e.class}: #{e.message}")
    end

    # 가구 안에 넣은 소스 보관함 소스의 미리보기 사진 → { pid => [[이름, 파일]…] }
    #   만든 제안서의 가구 쪽과 같게, 그 소스만 따로 찍는다 (장면에 안 보이는 소스도 나오게). 한 번 찍은 것은 다시 쓴다
    def self.furn_fx_quick(model, list)
      out = {}
      todo = list.select { |fu| (fu[:items] || []).any? { |it| it[7] && it[5].respond_to?(:valid?) && it[5].valid? } }
      return out if todo.empty?
      view = model.active_view
      dir = File.join(File.dirname(__FILE__), '_info', 'zonepv')
      FileUtils.mkdir_p(dir)
      c0 = view.camera
      keep = [c0.eye, c0.target, c0.up, c0.perspective?, (c0.perspective? ? c0.fov : nil), (c0.perspective? ? nil : c0.height)]
      begin
        todo.each do |fu|
          seen = {}
          fxl = []
          fu[:items].each do |it|
            next unless it[7] && it[5].respond_to?(:valid?) && it[5].valid?
            nm = it[1].to_s.empty? ? it[0].to_s : it[1].to_s
            next if seen[nm] || fxl.size >= 8
            seen[nm] = true
            fe = it[5]
            k2 = "#{File.basename(model.path.to_s)}|#{nm}|#{fe.definition.name}|#{fe.material ? fe.material.display_name : ''}|#{fe.definition.bounds.diagonal.to_f.round(1)}|f1".unpack('U*').inject(7) { |h, ch| (h * 131 + ch) % 2_147_483_647 }.to_s(36)
            ff = File.join(dir, "ffx_#{k2}.png")
            Read.alone_shot(model, view, fe, it[6], ff) unless File.exist?(ff)
            fxl << [nm, ff] if File.exist?(ff)
          end
          out[fu[:pid]] = fxl unless fxl.empty?
        end
      ensure
        e, t, u, per, fov, hgt = keep
        back = Sketchup::Camera.new(e, t, u)
        back.perspective = per
        per ? (back.fov = fov if fov) : (back.height = hgt if hgt)
        view.camera = back
      end
      out
    rescue StandardError => er
      DabinProposal.log("가구 소스 미리보기 오류: #{er.class}: #{er.message}")
      {}
    end

    def self.zone_fx; @zone_fx || {}; end
    def self.zone_fins; @zone_fins || {}; end
    def self.zone_reuse; @zone_reuse || {}; end
    def self.zone_img; @zone_img || {}; end

    # 저장 자리: 문서 / "<업체명> 제안서" / "<고객명> 제안서"  (다른 고객의 제안서도 같은 업체 폴더 안에 고객별로 모인다)
    def self.out_dir(client)
      co = DabinProposal.company.to_s.gsub(%r{[\\/:*?"<>|]}, ' ').strip
      co = '다빈인테리어' if co.empty?
      base = File.join((ENV['USERPROFILE'] || Dir.home).tr('\\', '/'), 'Documents', "#{co} 제안서")
      safe = client.to_s.gsub(%r{[\\/:*?"<>|]}, ' ').strip
      dir = File.join(base, safe.empty? ? '제안서' : "#{safe} 제안서")             # 같은 고객이면 같은 폴더 — 모델을 고친 뒤 다시 만들면 그 자리에 새로 덮어쓴다
      FileUtils.mkdir_p(dir)
      dir
    end

    # PDF 를 만든 뒤 폴더 정리: 장면 컷(장면 이름으로)과 PDF 만 남기고, 만드는 데 쓴 캡처(평면도·소스·가구 사진 등)와 작업 파일은 지운다.
    #   이 루비가 만든 이름의 파일만 지운다 (사용자가 넣어 둔 다른 파일은 건드리지 않는다)
    def self.tidy_dir(dir, zone_names)
      zone_names.each_with_index do |nm, i|
        src = File.join(dir, format('zone_%02d.png', i + 1))
        next unless File.exist?(src)
        safe = nm.to_s.gsub(%r{[\\/:*?"<>|]}, ' ').strip
        FileUtils.mv(src, File.join(dir, format('%02d %s.png', i + 1, safe.empty? ? '장면' : safe)), force: true)
      end
      Dir.children(dir).each do |f|
        pth = File.join(dir, f)
        next unless File.file?(pth)
        next unless f =~ /\A(plan|iso|zone_\d+|fx_\d+_\d+|ffx_.+|furn_\d+_.+|appl_\d+|light_\d+|tag_\d+_\d+|logo)\.(png|jpe?g)\z/i || f == '제안서.html' || f == 'data.json'
        File.delete(pth) rescue nil
      end
    rescue StandardError => e
      DabinProposal.log("폴더 정리 오류: #{e.class}: #{e.message}")
    end

    def self.shot(view, path, w, h, clear)
      wr = lambda { view.write_image({ filename: path, width: w, height: h, antialias: true, transparent: clear, compression: 0.9 }) }
      clear ? Read.plain_bg(view.model) { wr.call } : wr.call          # 배경 없이 찍을 때는 하늘 · 땅을 잠깐 끈다
    end

    # 목공 사진은 윤곽선을 굵게 찍는다 (흰 벽 앞의 흰 가벽처럼 색이 같은 것도 제안서에서 선이 보이게). 찍고 나면 스타일을 그대로 되돌린다
    def self.bold_lines(model, width)
      ro = model.rendering_options
      keep = { 'DrawSilhouettes' => ro['DrawSilhouettes'], 'SilhouetteWidth' => ro['SilhouetteWidth'] }
      begin
        ro['DrawSilhouettes'] = true
        ro['SilhouetteWidth'] = width
        yield
      ensure
        keep.each { |k, v| ro[k] = v unless v.nil? || ro[k] == v }
      end
    end

    # 지금 보이는 것만의 크기 (꺼진 태그·숨긴 것·도면 그림·보조선·치수는 뺀다) — 이걸 기준으로 화면에 꽉 차게 찍는다
    def self.visible_bounds(model)
      list = []
      model.entities.each do |e|
        next if e.is_a?(Sketchup::Image) || e.is_a?(Sketchup::ConstructionLine) || e.is_a?(Sketchup::ConstructionPoint) ||
                e.is_a?(Sketchup::Text) || e.is_a?(Sketchup::Dimension) || e.is_a?(Sketchup::SectionPlane)
        next unless e.respond_to?(:bounds)
        next if e.respond_to?(:hidden?) && e.hidden?
        next if e.respond_to?(:layer) && e.layer && !e.layer.visible?
        b = e.bounds
        list << b unless b.empty?
      end
      # 집에서 아주 멀리(80m 넘게) 혼자 떨어져 있는 것은 집의 크기로 치지 않는다.
      #   (그런 것이 하나라도 끼면 그림 틀이 수백 미터로 커져서 평면도·아이소가 한쪽으로 쏠리고 잘린다)
      if list.size > 2
        mid = lambda { |a| a.sort[a.size / 2] }
        c = Geom::Point3d.new(mid.call(list.map { |b| b.center.x.to_f }), mid.call(list.map { |b| b.center.y.to_f }), mid.call(list.map { |b| b.center.z.to_f }))
        near = list.select { |b| b.center.distance(c).to_f <= 80_000.0 * MM }
        list = near unless near.empty?
      end
      bb = Geom::BoundingBox.new
      list.each { |b| bb.add(b) }
      bb.empty? ? model.bounds : bb
    end

    def self.sc(v, k)
      Geom::Vector3d.new(v.x * k, v.y * k, v.z * k)
    end

    # 주어진 방향에서 본 평행 카메라: 상자(bb)가 그림(가로:세로 = asp)에 살짝 여백만 두고 꽉 차게.
    # [카메라, 그림 한가운데의 모델 좌표, 오른쪽 방향, 위쪽 방향, 그림 가로 길이, 그림 세로 길이]
    # 하부장 세트(다리별 기록이 있는 것)를 찍을 방향: 다리마다의 앞(문 쪽)을 보고 정한다
    #   ㄱ자·ㄷ자 = 항상 안쪽(문이 보이는 쪽)에서 · 일자 = 그 다리의 앞에서. [lx, ly(벽 쪽), 찍는 방향 또는 nil] · 기록이 없으면 nil
    def self.set_dir(fu)
      legs = JSON.parse(fu[:e].get_attribute('DabinFurniture', 'legs').to_s)
      return nil unless legs.is_a?(Array) && !legs.empty?
      ax = legs.map do |lg|
        next nil unless lg['t'].is_a?(Array) && lg['t'].size == 16 && lg['dim'].is_a?(Array)
        tw = fu[:wt] * Geom::Transformation.new(lg['t'])
        x = Geom::Vector3d.new(tw.xaxis.x, tw.xaxis.y, 0); y = Geom::Vector3d.new(tw.yaxis.x, tw.yaxis.y, 0)
        next nil if x.length.to_f < 1.0e-6 || y.length.to_f < 1.0e-6
        [x.normalize, y.normalize, lg['dim'][0].to_f]
      end.compact
      return nil if ax.empty?
      main = ax.max_by { |q| q[2] }
      sum = Geom::Vector3d.new(0, 0, 0)
      ax.each { |q| sum = Geom::Vector3d.new(sum.x + q[1].x, sum.y + q[1].y, 0) unless ax.index(q) != ax.index { |r| (r[1] % q[1]) > 0.9 } }      # 같은 방향 다리는 한 번만
      dv = nil
      if ax.map { |q| q[1] }.any? { |v| (v % main[1]).abs < 0.5 } && sum.length.to_f > 0.3      # 꺾인 세트: 벽 쪽들을 더한 방향으로 본다 = 안쪽에서
        sum.normalize!
        dv = Geom::Vector3d.new(sum.x, sum.y, -0.5)
      end
      [main[0], main[1], dv]
    rescue StandardError
      nil
    end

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

    # 상자 기준으로 잡은 뒤, 실제로 그려지는 부분만 다시 재서 그림 한가운데에 꽉 차게 맞춘다
    #   (상자에는 꺼진 것·안 보이는 것의 자리까지 들어가 그림이 한쪽으로 쏠릴 수 있다)
    def self.fit_tight(model, bb, dir, up, asp)
      cam, ctr, right, upv, gw, gh = fit_camera(bb, dir, up, asp)
      d = cam.direction
      back = cam.eye.distance(ctr).to_f
      nx = 64; ny = 40
      x0 = y0 = 1.0e18; x1 = y1 = -1.0e18
      ny.times do |j|
        nx.times do |i|
          fx = (i + 0.5) / nx - 0.5; fy = (j + 0.5) / ny - 0.5
          o = ctr + sc(right, fx * gw) + sc(upv, fy * gh) - sc(d, back)
          next unless model.raytest([o, d], true)
          x0 = fx if fx < x0; x1 = fx if fx > x1; y0 = fy if fy < y0; y1 = fy if fy > y1
        end
      end
      return [cam, ctr, right, upv, gw, gh] if x1 < x0
      x0 -= 0.5 / nx; x1 += 0.5 / nx; y0 -= 0.5 / ny; y1 += 0.5 / ny
      w = (x1 - x0) * gw; h = (y1 - y0) * gh
      ctr2 = ctr + sc(right, (x0 + x1) / 2.0 * gw) + sc(upv, (y0 + y1) / 2.0 * gh)
      hgt = [h, w / asp].max * 1.05
      return [cam, ctr, right, upv, gw, gh] if hgt < 1.0
      c2 = Sketchup::Camera.new(ctr2 - sc(d, back), ctr2, upv)
      c2.perspective = false
      c2.height = hgt
      [c2, ctr2, right, upv, hgt * asp, hgt]
    rescue StandardError => e
      DabinProposal.log("그림 맞추기 오류: #{e.class}: #{e.message}")
      fit_camera(bb, dir, up, asp)
    end

    # 미리보기용 평면도·아이소: 설정창을 열 때 지금 모델 그대로 바로 찍는다 (천장만 잠깐 끄고, 끝나면 되돌린다) → [평면도 파일, 아이소 파일]
    # 장면(구역) 미리보기 사진: 저장해 둔 장면의 카메라 자리에서, 천장을 켠 채로 한 장씩 찍어 둔다 → { 장면 이름 => 파일 }
    #   한 번 찍은 것은 카메라가 그대로면 다시 쓰고(가볍게), force 면(새로고침) 전부 다시 찍는다
    # 장면 사진은 세 토막으로 나눠 둔다: 준비(zone_begin) → 장면 하나씩(zone_one) → 마무리(zone_end)
    #   창을 띄울 때는 장면 하나 찍고 스케치업에 숨 돌릴 틈을 준다 (zone_run) — 한 번에 몰아서 찍으면 그동안 '응답 없음'이 뜬다
    def self.zone_begin(model, force, fresh)
      view = model.active_view
      dir = File.join(File.dirname(__FILE__), '_info', 'zonepv')
      FileUtils.mkdir_p(dir)
      pages = model.pages.select { |pg| pg.use_camera? }.first(30)
      zkey = lambda do |pg|
        c = pg.camera
        "#{File.basename(model.path.to_s)}|#{pg.name}|#{(c.eye.to_a + c.target.to_a).map { |v| v.round(1) }.join(',')}|#{c.perspective? ? c.fov.round(1) : c.height.round(1)}".unpack('U*').inject(7) { |h, ch| (h * 131 + ch) % 2_147_483_647 }.to_s(36)
      end
      # 지난번에 찍은 뒤로 모델이 그대로면(장면 · 태그 켜짐도 그대로) 다시 찍지 않고 그때 것을 그대로 쓴다
      # 루비 코드가 바뀌었으면(읽는 방식이 달라졌을 수 있으니) 그때 것을 쓰지 않고 다시 읽는다
      state = [pages.map { |pg| zkey.call(pg) }, state_sig(model), (File.mtime(__FILE__).to_i rescue 0)]
      ready = @zq_ready
      @zq_ready = false
      if (fresh || ready) && !force && @zq_keep && @zq_keep[0] == state && @zq_keep[1].values.all? { |f| File.exist?(f) }
        @zone_fx, @zone_fins, @zone_reuse, @zone_img = @zq_keep[2]
        return { cached: @zq_keep[1].dup, pages: [] }
      end
      @zq_keep = nil
      @zone_fx = {}; @zone_fins = {}; @zone_reuse = {}; @zone_img = {}
      Read.obj_reset
      c0 = view.camera
      ctx = { model: model, view: view, dir: dir, pages: pages, zkey: zkey, state: state, out: {}, again: (force ? {} : nil),
              lay: model.layers.map { |l| [l, l.visible?] },
              keep: [c0.eye, c0.target, c0.up, c0.perspective?, (c0.perspective? ? c0.fov : nil), (c0.perspective? ? nil : c0.height)] }
      model.layers.each { |l| l.visible = true if !l.visible? && l.name.to_s.include?('천장') } unless pages.empty?          # 장면에는 천장이 보여야 한다
      ctx
    end

    def self.zone_one(ctx, pg)
      model = ctx[:model]; view = ctx[:view]
      c = pg.camera
      f = File.join(ctx[:dir], "#{ctx[:zkey].call(pg)}_w.png")
      nc = Sketchup::Camera.new(c.eye, c.target, c.up)
      nc.perspective = c.perspective?
      c.perspective? ? (nc.fov = c.fov) : (nc.height = c.height)
      view.camera = nc
      shot(view, f, 1280, 720, true)          # 지금 모델 그대로 찍는다 (새로 넣은 것이 바로 보이게). 만든 제안서의 장면 사진과 같은 비율(16:9) · 배경 없이
      begin          # 이 장면의 마감재도 지금 모델 그대로 읽는다 (만들지 않아도 미리보기에 나오게)
        view.camera = nc
        fr = fins_of(Read.visible(model, view, nil, 36, 22))
        @zone_fins[pg.name.to_s] = fr[0]
        @zone_reuse[pg.name.to_s] = fr[1].uniq { |r| r[0, 2] }          # 재사용 목록도 지금 모델 그대로 (새로고침만 해도 바뀌게)
      rescue StandardError => e3
        DabinProposal.log("장면 마감재 읽기 오류: #{e3.class}: #{e3.message}")
      end
      ctx[:out][pg.name.to_s] = f if File.exist?(f)
      @zone_img[pg.name.to_s] = f if File.exist?(f)
      # 이 장면의 소스 사진 (만든 제안서와 같게 미리보기에도 넣는다)
      return unless c.perspective?
      fxl = []
      Read.zone_sources(model, pg.name.to_s, c, 16.0 / 9.0).each do |on, fe, ftr|
        ff = Read.fx_cached(model, view, on, fe, ftr, ctx[:again])          # 같은 소스는 한 번만 찍는다
        fxl << [on, ff] if ff
      end
      @zone_fx[pg.name.to_s] = fxl
    end

    def self.zone_end(ctx, ok)
      return if ctx.nil? || ctx[:cached]
      ctx[:lay].each { |l, v| l.visible = v if l.valid? && l.visible? != v }
      e, t, u, per, fov, hgt = ctx[:keep]
      back = Sketchup::Camera.new(e, t, u)
      back.perspective = per
      per ? (back.fov = fov if fov) : (back.height = hgt if hgt)
      ctx[:view].camera = back
      @zq_keep = [ctx[:state], ctx[:out].dup, [@zone_fx, @zone_fins, @zone_reuse, @zone_img]] if ok
    end

    # 한 번에 다 찍는다 (제안서 창을 그릴 때: 방금 zone_run 으로 찍어 둔 것이 있으면 그것을 그대로 쓴다)
    def self.zone_quick(model, force = false, fresh = false)
      ctx = zone_begin(model, force, fresh)
      return ctx[:cached] if ctx[:cached]
      ok = false
      begin
        ctx[:pages].each { |pg| zone_one(ctx, pg) }
        ok = true
      ensure
        zone_end(ctx, ok)
      end
      ctx[:out]
    rescue StandardError => e
      DabinProposal.log("장면 미리보기 사진 오류: #{e.class}: #{e.message}")
      {}
    end

    # 평면도 · 아이소 → 장면 하나씩, 사이사이 스케치업에 틈을 주며 찍어 둔다. 다 되면 done 을 부른다
    #   tick(지금 몇 번째, 모두 몇 개) 이 false 를 주면(창을 닫았다) 그만둔다
    def self.zone_run(model, force, fresh, tick = nil, &done)
      zone_cancel
      ctx = nil; idx = -1; busy = false
      stop = lambda do |ok|
        UI.stop_timer(@ztimer) if @ztimer
        @ztimer = nil
        zone_end(ctx, ok)
        @zctx = nil
        @zq_ready = ok; @qv_ready = ok
        done.call
      end
      @ztimer = UI.start_timer(0.02, true) do
        next if busy
        busy = true
        begin
          if tick && tick.call([idx, 0].max, ctx ? ctx[:pages].size : 0) == false
            stop.call(false)
          elsif idx < 0
            quick_views(model, fresh)
            ctx = zone_begin(model, force, fresh)
            @zctx = ctx
            idx = 0
          elsif idx >= ctx[:pages].size
            stop.call(true)
          else
            zone_one(ctx, ctx[:pages][idx])
            idx += 1
          end
        rescue StandardError => e
          DabinProposal.log("장면 미리보기 사진 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
          stop.call(false)
        ensure
          busy = false
        end
      end
    end

    # 찍는 도중에 그만둘 때: 화면(카메라 · 태그)을 원래대로 돌려놓는다
    def self.zone_cancel
      return unless @ztimer
      UI.stop_timer(@ztimer)
      @ztimer = nil
      zone_end(@zctx, false)
      @zctx = nil
    rescue StandardError => e
      DabinProposal.log("장면 사진 그만두기 오류: #{e.class}: #{e.message}")
    end

    # 사진을 다시 찍어야 하는지 가리는 표시: 파일 · 태그 켜짐 · 면/재질/소스 개수
    def self.state_sig(model)
      "#{File.basename(model.path.to_s)}|#{model.layers.map { |l| l.visible? ? '1' : '0' }.join}|#{model.number_faces}|#{model.materials.size}|#{model.definitions.size}|#{model.entities.size}"
    end

    def self.quick_views(model, fresh = false)
      tmp_sweep(model)
      qsig = state_sig(model)
      qready = @qv_ready
      @qv_ready = false
      return @qv_keep[1] if (fresh || qready) && @qv_keep && @qv_keep[0] == qsig && @qv_keep[1][0, 2].all? { |f| f && File.exist?(f) }          # 모델이 그대로면 평면도 · 아이소도 그때 것을 쓴다
      @qv_keep = nil
      view = model.active_view
      dir = File.join(File.dirname(__FILE__), '_info', 'pv')
      FileUtils.mkdir_p(dir)
      lay = model.layers.map { |l| [l, l.visible?] }
      c0 = view.camera
      keep = [c0.eye, c0.target, c0.up, c0.perspective?, (c0.perspective? ? c0.fov : nil), (c0.perspective? ? nil : c0.height)]
      pf = File.join(dir, 'plan.png'); jf = File.join(dir, 'iso.png'); geo = nil
      # 천장 묶음 안에 들어가 고치는 중이면 스케치업이 그 천장 태그를 끄지 못하게 한다 → 그동안은 지난번에 찍은 평면도 · 아이소를 그대로 쓴다
      if (model.active_path || []).any? { |x| x.layer && x.layer.name.to_s.include?('천장') }
        DabinProposal.log('평면도 · 아이소: 천장 묶음을 고치는 중이라 지난번 그림을 그대로 씀')
        return @qv_last if @qv_last && @qv_last[0, 2].all? { |f| File.exist?(f) }
        return [File.exist?(pf) ? pf : nil, File.exist?(jf) ? jf : nil, nil]
      end
      begin
        model.layers.each { |l| l.visible = false if l.visible? && l.name.to_s.include?('천장') }
        bb = visible_bounds(model)
        top = fit_tight(model, bb, Geom::Vector3d.new(0, 0, -1), Geom::Vector3d.new(0, 1, 0), ASP)
        geo = top[1, 5]
        view.camera = top[0]
        Read.with_skip_ceil(model) do
          shot(view, pf, 1020, (1020 / ASP).round, true)
          view.camera = fit_tight(model, bb, Geom::Vector3d.new(1, 1, -0.9), Geom::Vector3d.new(0, 0, 1), ASP)[0]
          shot(view, jf, 1020, (1020 / ASP).round, true)
        end
      ensure
        lay.each { |l, v| l.visible = v if l.valid? && l.visible? != v }
        e, t, u, per, fov, hgt = keep
        back = Sketchup::Camera.new(e, t, u)
        back.perspective = per
        per ? (back.fov = fov if fov) : (back.height = hgt if hgt)
        view.camera = back
      end
      @qv_keep = [qsig, [pf, jf, geo]] if geo && File.exist?(pf) && File.exist?(jf)
      @qv_last = [pf, jf, geo] if geo && File.exist?(pf) && File.exist?(jf)
      [pf, jf, geo]
    rescue StandardError => e
      DabinProposal.log("미리보기 그림 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
      [nil, nil]
    end

    # 가구 사진에 같이 나와야 하는 것: 가구와는 따로 놓였지만 가구 자리 안에 들어 있는 물건 (오픈장 안의 간접등·콘센트·소품 등).
    #   가구를 허공에 복사할 때 이것들도 같이 복사한다 → 복사본들
    def self.companions(model, fu, shift)
      out = []
      return out if fu[:pset]                # 도안으로 만든 장: 상판 · 옆판 · 막음까지 이미 묶여 있다 (또 복사하면 같은 것이 겹친다)
      b = fu[:e].definition.bounds
      inv = fu[:wt].inverse
      pad = 60.0 * MM
      big = b.diagonal.to_f
      # 가구가 다른 묶음 안에 들어 있으면 곁의 물건(상판 등)도 그 묶음 안에 있다 → 가구가 놓인 자리(같은 묶음 안)에서 찾는다
      par = fu[:e].parent
      ptr = par.is_a?(Sketchup::Model) ? Geom::Transformation.new : fu[:wt] * fu[:e].transformation.inverse
      mytop = Read.set_top(fu[:e])
      scan = [[par.entities.to_a, ptr]]
      scan << [model.entities.to_a.reject { |x| x.respond_to?(:definition) && x.definition == par }, Geom::Transformation.new] unless par.is_a?(Sketchup::Model)
      scan.each do |list, ptr|
      list.each do |x|
        next unless (x.is_a?(Sketchup::Group) || x.is_a?(Sketchup::ComponentInstance)) && x.valid? && x != fu[:e]
        next if x.hidden? || !x.layer.visible?
        unless x == mytop                                      # 이 세트의 상판은 언제나 같이 찍는다
          # 가구의 일부가 아닌 것(걸레받이 · 몰딩 · 문 · 바닥 · 천장 · 타일 · 샤시 · 커튼 · 사람)은 곁에 있어도 같이 찍지 않는다
          next if [x, x.definition].any? { |y| (ds = y.attribute_dictionaries) && ds.any? { |dd| dd.name.to_s =~ /\A(DabinBaseboard|DabinSlab|DabinWell|DabinDoorFit|DabinJungmun|DabinArch|DabinLintel|DabinSash|DabinCurtain|DabinPeople|DabinHinge|DABIN_|TileEntry_)/ } }
          next if [x.name.to_s, x.definition.name.to_s].any? { |t| t =~ /걸레받이|몰딩/ }
          xb = x.bounds
          next if xb.empty? || xb.diagonal.to_f >= big          # 가구보다 큰 것(벽·바닥 묶음 등)은 아니다
          q = inv * (ptr * xb.center)
          next unless q.x >= b.min.x - pad && q.x <= b.max.x + pad && q.y >= b.min.y - pad && q.y <= b.max.y + pad && q.z >= b.min.z - pad && q.z <= b.max.z + pad
        end
        c = Make.tmp_add(model, x.definition, Geom::Transformation.translation(shift) * ptr * x.transformation)
        c.material = x.material
        out << c
        break if out.size >= 40
      end
      end
      out
    rescue StandardError => er
      DabinProposal.log("가구 곁 물건 복사 오류: #{er.class}: #{er.message}")
      out || []
    end

    # 특이사항 사진의 카메라: 그 자리를, 그 방향에서 (살짝 위에서) 본다. shift = 따로 놓은 복사본까지 옮긴 거리
    def self.sp_camera(sp, shift)
      c = sp[:c] + shift
      rt = sp[:dir] * Z_AXIS
      rt.normalize!
      hw2 = sp[:w] / 2.0 + 180.0 * MM; hh2 = sp[:h] / 2.0 + 120.0 * MM
      bb = Geom::BoundingBox.new
      [-1, 1].each { |a| [-1, 1].each { |b| bb.add(Geom::Point3d.new(c.x + rt.x * hw2 * a, c.y + rt.y * hw2 * a, c.z + hh2 * b)) } }
      fit_camera(bb, Geom::Vector3d.new(sp[:dir].x, sp[:dir].y, sp[:manual] ? 0.0 : -0.22), Geom::Vector3d.new(0, 0, 1), 1.5)[0]
    end

    # 특이사항 하나의 그림 자료: 자동으로 찾은 것은 위에서 본 모습에 주황 자리 + 화살표, 직접 단 설명은 큰 사진 위에 글자
    def self.sp_meta(sp, shift, isogeo, topxy)
      if sp[:manual]
        return {} unless isogeo.is_a?(Array) && isogeo[0]
        ctr, right, upv, gw, gh = isogeo
        v = (sp[:c] + shift) - ctr
        { 'ix' => ((v % right) / gw + 0.5).round(4), 'iy' => (0.5 - (v % upv) / gh).round(4) }
      else
        h = { 'poly' => sp[:pts].map { |q| topxy.call(q) }, 'to' => topxy.call(sp[:c].offset(sp[:dir].reverse, sp[:dep] / 2.0 + 50.0 * MM)),
              'from' => topxy.call(sp[:c].offset(sp[:dir].reverse, sp[:dep] / 2.0 + 420.0 * MM)) }
        # '위에서 본 모습'을 넣지 않으므로, 자동으로 찾은 특이사항(식기세척기 자리 등)도 사선 사진 위에 글자를 찍는다: 그 자리의 앞면 가운데
        if isogeo.is_a?(Array) && isogeo[0]
          ctr, right, upv, gw, gh = isogeo
          v = (sp[:c].offset(sp[:dir].reverse, sp[:dep] / 2.0) + shift) - ctr
          h['ix'] = ((v % right) / gw + 0.5).round(4)
          h['iy'] = (0.5 - (v % upv) / gh).round(4)
        end
        h
      end
    end

    # 미리보기용 가구 사진: 설정창을 열 때 가구마다 그 가구만 따로 ① 비스듬히(키큰장은 정면) ② 위에서 찍어 루비 폴더에 둔다.
    #   가구가 바뀌면(정의가 달라지면) 다시 찍고, 그대로면 전에 찍은 것을 쓴다 → { pid => [사진, 위 사진, { 'items' => [[x, y]…], 'specials' => […] }] }
    DOOR_TAG = '다빈 붙박이장 문'          # 가구 루비가 붙박이장·신발장의 문과 손잡이에 붙이는 태그 (끄면 안쪽이 보인다)

    # 문을 뗀 안쪽 모습도 보여 줄 가구인가: 붙박이장(신발장·화장대 포함). 앞뒤 두 장을 쓰는 가구는 뺀다
    def self.inner?(model, fu)
      fu[:kind] == '붙박이장' && !fu[:both] && !model.layers[DOOR_TAG].nil? &&
        ([fu[:e]] + (fu[:mates] || []).map { |mt| mt[:e] }).all? { |x| x.get_attribute('DabinFurniture', 'tab').to_s == 'closet' || x.get_attribute('DabinFurniture', 'kind').to_s == 'closetset' }      # (신발장 · 화장대는 안쪽 사진을 넣지 않는다)
    end

    # 문 태그를 잠깐 끄고 blk 를 한다 (끝나면 원래대로)
    def self.doors_off(model)
      ly = model.layers[DOOR_TAG]
      was = ly ? ly.visible? : nil
      ly.visible = false if ly && was
      yield
    ensure
      ly.visible = true if ly && was
    end

    def self.furn_quick(model, furns)
      out = {}
      dir = File.join(File.dirname(__FILE__), '_info', 'furnshots')
      FileUtils.mkdir_p(dir)
      view = model.active_view
      c0 = view.camera
      keep = [c0.eye, c0.target, c0.up, c0.perspective?, (c0.perspective? ? c0.fov : nil), (c0.perspective? ? nil : c0.height)]
      moved = false
      begin
        furns.first(12).each do |fu|
          look = lambda { |x| x && x.valid? ? "#{x.material ? x.material.display_name : '-'}@#{x.definition.guid}" : '' }
          tops = Read.set_top(fu[:e])
          inner = inner?(model, fu)
          glassy = fu[:kind] == '중문' && fu[:glass] ? true : false
          sig = "v24#{fu[:both] ? 'b' : ''}#{inner ? 'i' : ''}#{glassy ? 'g' : ''}#{fu[:jdir] ? 'j' : ''}#{look.call(fu[:e])}|#{look.call(tops)}|#{(fu[:mates] || []).map { |mt| look.call(mt[:e]) }.join(',')}|#{[fu[:door], fu[:top], fu[:niche], fu[:wood], fu[:wood2]].map { |q| q ? "#{q[0]}#{q[1].join('.')}" : '' }.join('/')}|#{fu[:both] ? 'b' : ''}|#{(fu[:mates] || []).map { |mt| "#{mt[:e].persistent_id}:#{mt[:e].definition.guid}" }.join(',')}|#{File.basename(model.path.to_s)}|#{fu[:pid]}|#{fu[:e].definition.guid}|#{fu[:items].size}|#{(fu[:specials] || []).size}|#{fu[:back] ? fu[:back].to_a.map { |v| v.round(1) }.join(',') : ''}|#{(fu[:specials] || []).map { |sp| (sp[:c].to_a + sp[:dir].to_a).map { |v| v.round(1) }.join(',') }.join(';')}|v8"
          key = sig.unpack('U*').inject(7) { |h, c| (h * 131 + c) % 2_147_483_647 }.to_s(36)
          fa = File.join(dir, "#{key}_a.png"); fb = File.join(dir, "#{key}_b.png"); fj = File.join(dir, "#{key}.json")
          fa2 = File.join(dir, "#{key}_a2.png")
          if File.exist?(fa) && File.exist?(fb) && File.exist?(fj) && (!(fu[:both] || inner || glassy) || File.exist?(fa2))
            out[fu[:pid]] = [fa, fb, (JSON.parse(File.read(fj, encoding: 'UTF-8')) rescue {})]
            next
          end
          cp = nil
          extra = nil
          begin
            bbm = Make.visible_bounds(model)
            # 따로 찍을 자리: 모델에서 멀리 옆·위로 떨어진 곳 (위에서 찍을 때 밑의 실제 집·가구가 비쳐 보이지 않게)
            far = Make.clear_spot(model, Geom::Point3d.new(bbm.max.x + 200_000.0 * MM, bbm.max.y + 200_000.0 * MM, bbm.max.z + 40_000.0 * MM))
            shift = far - fu[:wt].origin
            cp = Make.tmp_add(model, fu[:e].definition, Geom::Transformation.translation(shift) * fu[:wt])
            cp.material = fu[:e].material
            extra = companions(model, fu, shift)
            (fu[:mates] || []).each do |mt|                      # 이어 짠 옆 가구도 같이 놓고 찍는다
              c2 = Make.tmp_add(model, mt[:e].definition, Geom::Transformation.translation(shift) * mt[:wt])
              c2.material = mt[:e].material
              extra << c2
              extra.concat(companions(model, mt, shift))
            end
            moved = true
            cbb = Geom::BoundingBox.new; cbb.add(cp.bounds)          # 상판 등 곁의 물건까지 다 들어오게 잰다
            extra.each { |x| cbb.add(x.bounds) if x.valid? }
            lx = fu[:wt].xaxis; ly = fu[:wt].yaxis
            (ly = fu[:back]; lx = ly * Z_AXIS) if fu[:back]
            lx = Geom::Vector3d.new(lx.x, lx.y, 0); ly = Geom::Vector3d.new(ly.x, ly.y, 0)
            lx = X_AXIS.clone if lx.length.to_f < 1.0e-6
            ly = Y_AXIS.clone if ly.length.to_f < 1.0e-6
            lx.normalize!; ly.normalize!
            sd = set_dir(fu) || fu[:jdir]
            (lx = sd[0]; ly = sd[1]) if sd
            dv = Geom::Vector3d.new(-0.5 * lx.x + 0.85 * ly.x, -0.5 * lx.y + 0.85 * ly.y, -0.5)
            dv = sd[2] if sd && sd[2]
            dv = Geom::Vector3d.new(ly.x, ly.y, 0) if %w[키큰장 중문].include?(fu[:kind])
            iso = fit_tight(model, cbb, dv, Geom::Vector3d.new(0, 0, 1), 16.0 / 9.0)
            view.camera = iso[0]
            jcam = fu[:kind] == '중문' ? front_camera(model, { e: fu[:e], wt: fu[:wt] }) : nil
            if jcam                                        # 중문은 따로 떼지 않고, 놓인 자리에서 정면으로 본다 (집 안 배경이 보이게)
              lay = model.layers.map { |l| [l, l.visible?] }
              begin
                model.layers.each { |l| l.visible = true if !l.visible? && l.name.to_s.include?('천장') }
                view.camera = jcam
                shot(view, fa, 1000, 562, true)
              ensure
                lay.each { |l, v| l.visible = v if l.valid? && l.visible? != v }
              end
            else
              shot(view, fa, 1000, 562, true)
            end
            if fu[:both]                                   # 앞뒤로 봐야 하는 가구: 반대쪽에서 한 장 더
              view.camera = fit_tight(model, cbb, Geom::Vector3d.new(-dv.x, -dv.y, dv.z), Geom::Vector3d.new(0, 0, 1), 16.0 / 9.0)[0]
              shot(view, fa2, 1000, 562, true)
            elsif inner                                    # 붙박이장: 문을 떼고 정면에서 본 안쪽 구성 한 장 더
              view.camera = fit_tight(model, cbb, Geom::Vector3d.new(ly.x, ly.y, 0), Geom::Vector3d.new(0, 0, 1), 16.0 / 9.0)[0]
              doors_off(model) { shot(view, fa2, 1000, 562, true) }
            elsif glassy && (gb = Read.glass_box(fu))      # 중문: 유리만 크게 한 장 더 (무늬·색이 보이게)
              gc = Geom::BoundingBox.new
              (0..7).each { |i| gc.add(gb.corner(i) + shift) }
              view.camera = fit_tight(model, gc, Geom::Vector3d.new(ly.x, ly.y, 0), Geom::Vector3d.new(0, 0, 1), 16.0 / 9.0)[0]
              shot(view, fa2, 1000, 562, true)
            else
              glassy = false
            end
            top = fit_tight(model, cbb, Geom::Vector3d.new(0, 0, -1), ly, 2.6)
            ctr, right, upv, gw, gh = top[1, 5]
            sps = fu[:specials] || []
            unless sps.all? { |sp| sp[:manual] }
              top[0].height = top[0].height * 1.5
              gw *= 1.5; gh *= 1.5
            end
            view.camera = top[0]
            shot(view, fb, 1000, 385, true)
            simgs = sps.each_with_index.map do |sp, k|          # 특이사항마다 그 방향에서 본 사진
              fs = File.join(dir, "#{key}_s#{k + 1}.png")
              view.camera = sp_camera(sp, shift)
              shot(view, fs, 600, 400, true)
              fs
            end
            fxy = lambda { |q| v = (q + shift) - ctr; [((v % right) / gw + 0.5).round(4), (0.5 - (v % upv) / gh).round(4)] }
            meta = { 'iso2' => (fu[:both] || inner || glassy ? fa2 : nil), 'iso2cap' => (inner ? '문을 뗀 모습 (내부 구성)' : (glassy ? "유리 확대 · #{fu[:glass][0]}" : nil)), 'rearz' => (fu[:rearz] || []).map { |poly| poly.map { |q| fxy.call(q) } }, 'items' => fu[:items].map { |it| fxy.call(it[2]) },
                     'specials' => sps.each_with_index.map { |sp, k| sp_meta(sp, shift, iso[1, 5], lambda { |q| fxy.call(q) }).merge('img' => simgs[k]) } }
            File.open(fj, 'w:UTF-8') { |f| f.write(meta.to_json) }
            out[fu[:pid]] = [fa, fb, meta]
          rescue StandardError => er
            DabinProposal.log("가구 미리보기 사진 오류(#{fu[:name]}): #{er.class}: #{er.message}")
          ensure
            Make.tmp_erase(model, cp)
            Make.tmp_erase(model, extra)
            extra = nil
          end
        end
      ensure
        if moved
          e, t, u, per, fov, hgt = keep
          back = Sketchup::Camera.new(e, t, u)
          back.perspective = per
          per ? (back.fov = fov if fov) : (back.height = hgt if hgt)
          view.camera = back
        end
      end
      out
    rescue StandardError => er
      DabinProposal.log("가구 미리보기 오류: #{er.class}: #{er.message}")
      {}
    end

    # 목공(아치게이트 · 반매립 벽)을 그 자리에서 정면으로 보는 카메라. 앞이 막혀 뒤로 물러설 수 없으면 가까이에서 넓게 본다
    WOOD_ASP = 16.0 / 9.0          # 장면 사진과 같은 비율
    # 우물천장은 방 안에서 올려다본다: 가장 트인 쪽으로 물러서서, 눈높이보다 조금 낮은 데서 우물천장 가운데를 본다
    def self.well_camera(model, it)
      c = it[:c]
      # 바닥 높이: 가운데와 네 군데에서 아래로 쏴서 가장 낮은 곳 (가운데에 실링팬·조명이 달려 있으면 거기에 먼저 닿는다)
      zs = [[0, 0], [0.3, 0.3], [-0.3, 0.3], [0.3, -0.3], [-0.3, -0.3]].map do |fx, fy|
        hit = model.raytest([Geom::Point3d.new(c.x + fx * it[:w], c.y + fy * it[:l], c.z - 50.0 * MM), Z_AXIS.reverse], true)
        hit ? hit[0].z : nil
      end.compact
      floor = zs.empty? ? c.z - 2400.0 * MM : zs.min
      floor = c.z - 2400.0 * MM if c.z - floor < 1500.0 * MM
      # 우물천장 바로 아래 바닥 가까이에서 곧게 올려다본다 (밑에서 본 정면). 긴 쪽이 사진의 가로가 되게 돌린다
      ez = floor + 100.0 * MM
      under = model.raytest([Geom::Point3d.new(c.x, c.y, c.z - 600.0 * MM), Z_AXIS.reverse], true)          # 바로 밑에 가구(식탁·침대)가 있으면 그 위에서 본다
      ez = [ez, under[0].z + 50.0 * MM].max if under && under[0].z < c.z - 900.0 * MM
      eye = Geom::Point3d.new(c.x, c.y, ez)
      tgt = Geom::Point3d.new(c.x, c.y, c.z)
      long, short, upv = it[:w] >= it[:l] ? [it[:w], it[:l], Y_AXIS] : [it[:l], it[:w], X_AXIS]
      half = [short / 2.0, long / 2.0 / WOOD_ASP].max * 1.25          # 둘레에 여유를 두고 다 들어오게
      fov = [[2.0 * Math.atan(half / eye.distance(tgt)) * 180.0 / Math::PI, 30.0].max, 115.0].min
      cam = Sketchup::Camera.new(eye, tgt, upv)
      cam.perspective = true
      cam.fov = fov
      cam
    rescue StandardError => e
      DabinProposal.log("우물천장 카메라 오류: #{e.class}: #{e.message}")
      nil
    end

    def self.front_camera(model, it)
      return well_camera(model, it) if it[:kind] == 'well'
      fr = Read.wood_front(it)
      return nil unless fr
      free = lambda do |sgn|
        d = sgn.positive? ? fr[:n] : fr[:n].reverse
        st = fr[:c].offset(d, fr[:t] / 2.0 + 20.0 * MM)
        hit = model.raytest([st, d], true)
        [hit ? st.distance(hit[0]) : 1.0e9, d]
      end
      a = free.call(1); b = free.call(-1)
      room, d = a[0] >= b[0] ? a : b                         # 앞이 더 트인 쪽에서 본다 (반매립 벽은 방 쪽, 아치는 넓은 방 쪽)
      fov = 42.0
      half = [fr[:h] / 2.0, fr[:w] / 2.0 / WOOD_ASP].max * 1.22      # 둘레에 여유를 두고 다 들어오게
      dist = half / Math.tan(fov * Math::PI / 360.0)
      lim = [room - 120.0 * MM, 500.0 * MM].max
      if dist > lim
        dist = lim
        fov = [2.0 * Math.atan(half / dist) * 180.0 / Math::PI, 105.0].min
      end
      cam = Sketchup::Camera.new(fr[:c].offset(d, fr[:t] / 2.0 + dist), fr[:c], Z_AXIS)
      cam.perspective = true
      cam.fov = fov
      cam
    rescue StandardError => e
      DabinProposal.log("목공 카메라 오류: #{e.class}: #{e.message}")
      nil
    end

    # 미리보기용 목공 사진 (아치게이트 · 반매립 벽): 그 자리에서 정면으로 한 장씩. 같은 것은 다시 찍지 않는다 → { pid => 파일 }
    def self.wood_quick(model, list)
      out = {}
      shots = list.reject { |it| %w[insul base mould].include?(it[:kind]) }.first(14)
      return out if shots.empty?
      dir = File.join(File.dirname(__FILE__), '_info', 'woodshots')
      FileUtils.mkdir_p(dir)
      view = model.active_view
      c0 = view.camera
      keep = [c0.eye, c0.target, c0.up, c0.perspective?, (c0.perspective? ? c0.fov : nil), (c0.perspective? ? nil : c0.height)]
      moved = false
      lay = model.layers.map { |l| [l, l.visible?] }
      begin
        model.layers.each { |l| l.visible = true if !l.visible? && l.name.to_s.include?('천장') }          # 장면 사진처럼 천장을 닫고 찍는다
        shots.each do |it|
          cam = front_camera(model, it)
          next unless cam
          sig = "w7|#{it[:pid]}|#{it[:e] ? it[:e].definition.guid : '-'}|#{it[:fins].inspect}|#{cam.eye.to_a.map { |v| v.round(1) }.join(',')}|#{cam.fov.round(1)}|#{model.materials.size}|#{model.definitions.size}"
          key = sig.unpack('U*').inject(7) { |h, c| (h * 131 + c) % 2_147_483_647 }.to_s(36)
          f = File.join(dir, "#{key}.png")
          unless File.exist?(f)
            view.camera = cam
            moved = true
            bold_lines(model, 3) { shot(view, f, 1280, 720, true) }          # (미리보기는 작게 줄여 보여서, 2 로 하면 선이 끊겨 흐릿해 보인다)
          end
          out[it[:pid]] = f if File.exist?(f)
        end
      ensure
        lay.each { |l, v| l.visible = v if l.valid? && l.visible? != v }
        if moved
          e, t, u, per, fov, hgt = keep
          back = Sketchup::Camera.new(e, t, u)
          back.perspective = per
          per ? (back.fov = fov if fov) : (back.height = hgt if hgt)
          view.camera = back
        end
      end
      out
    rescue StandardError => er
      DabinProposal.log("목공 미리보기 오류: #{er.class}: #{er.message}")
      {}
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
      tmp_sweep(model)
      view = model.active_view
      dir = out_dir(info['client'])
      st = { layers: model.layers.map { |l| [l, l.visible?] }, page: model.pages.selected_page,
             tt: model.options['PageOptions']['TransitionTime'] }
      # 조명 켜기/끄기 상태와 상관없이 제안서는 늘 같게 나온다: 만드는 동안 간접등은 켜고, 다운라이트 빛 기둥은 끈다 (끝나면 원래대로)
      lit = [['간접등', true], ['조명 빛', false]].map { |nm, want| ly = model.layers[nm]; ly ? [ly, ly.visible?, want] : nil }.compact
      lit.each { |ly, _was, want| ly.visible = want if ly.visible? != want }
      st[:layers] = model.layers.map { |l| [l, l.visible?] }
      oc = view.camera
      st[:cam] = [oc.eye, oc.target, oc.up, oc.perspective?, (oc.perspective? ? oc.fov : nil), (oc.perspective? ? nil : oc.height)]
      data = { 'company' => DabinProposal.company, 'client' => info['client'].to_s, 'addr' => info['addr'].to_s, 'period' => info['period'].to_s,
               'date' => Time.now.strftime('%Y-%m-%d'), 'zones' => [] }
      all_lights = []
      all_elec = []
      geo = nil
      idx = 0
      tags = Tags.list(model).reject { |t| Tags.furn_only?(model, t) }
      used = {}
      tno = 0
      temps = []
      restore = lambda do
        begin
          Make.tmp_erase(model, temps)
          temps.clear
          st[:layers].each { |l, v| l.visible = v if l.valid? && l.visible? != v }
          lit.each { |ly, was, _want| ly.visible = was if ly.valid? && ly.visible? != was }          # 간접등 · 다운라이트 빛을 원래 켜고 끈 상태로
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
      reusef = []                                   # 재사용 가구: 가구마다 한 쪽씩 만들지 않고, 평면도 위에 한 쪽으로 모아 표시한다
      pw = 2040; ph = (pw / ASP).round
      steps << ['조명 읽기 · 천장 끄기', lambda do
        model.options['PageOptions']['TransitionTime'] = 0.0
        all_lights = Read.lights(model)
        all_elec = Read.elec(model)
        model.layers.each { |l| l.visible = false if l.visible? && l.name.to_s.include?('천장') }     # 천장만 끈다 (조명은 그대로 보인다)
        bb = visible_bounds(model)
        cam, ctr, right, upv, gw, gh = fit_tight(model, bb, Geom::Vector3d.new(0, 0, -1), Geom::Vector3d.new(0, 1, 0), ASP)
        geo = [ctr, right, upv, gw, gh, bb]
        view.camera = cam
      end]
      steps << ['평면도 캡처', lambda do
        Read.with_skip_ceil(model) { shot(view, File.join(dir, 'plan.png'), pw, ph, true) }
        data['plan'] = 'plan.png'
        view.camera = fit_tight(model, geo[5], Geom::Vector3d.new(1, 1, -0.9), Geom::Vector3d.new(0, 0, 1), ASP)[0]
      end]
      steps << ['아이소 캡처', lambda do
        Read.with_skip_ceil(model) { shot(view, File.join(dir, 'iso.png'), pw, ph, true) }
        data['iso'] = 'iso.png'
        items = Read.light_marks(all_lights, geo)
        data['reusef'] = Read.reuse_marks(reusef, geo, model)
        data['elec'] = Read.elec_marks(all_elec, geo)
        data['lights'] = { 'items' => items, 'table' => Read.light_table(all_lights) }
        data['lights']['shots'] = []
        st[:layers].each { |l, v| l.visible = v if l.valid? && l.visible? != v }      # 태그를 원래대로
        # 등기구 종류마다 한 개씩, 그 물건만 따로 찍는다: 집 위 먼 허공에 잠깐 복사해 놓고 (배경 없음) 모두 같은 각도로 찍은 뒤 지운다
        far = Geom::Point3d.new(geo[5].center.x, geo[5].center.y, geo[5].max.z + 40_000.0 * MM)
        kinds = {}
        all_lights.each { |l| kinds[[l[1].to_s, l[0].to_s]] ||= l unless l[1].to_s == 'cove' }
        add = []
        kinds.each_with_index do |((kind, name), l), li|
          lf = format('light_%02d.png', li + 1)
          add << ["조명 '#{name.to_s[0, 12]}' 따로 놓기", lambda do
            tr = Geom::Transformation.translation(far - l[4].origin) * l[4]
            cp = Make.tmp_add(model, l[3].definition, tr)
            temps << cp
            c = cp.bounds.center
            dg = [cp.bounds.diagonal.to_f, 30.0 * MM].max
            v = Geom::Vector3d.new(-0.5, -0.7, -0.55); v.length = dg * 1.7
            cam = Sketchup::Camera.new(c.offset(v), c, Z_AXIS)
            cam.perspective = true
            cam.fov = 30.0
            view.camera = cam
          end]
          add << ["조명 '#{name.to_s[0, 12]}' 캡처", lambda do
            shot(view, File.join(dir, lf), 600, 480, true)
            data['lights']['shots'] << { 'kind' => kind, 'name' => name, 'img' => lf }
            Make.tmp_erase(model, temps)
            temps.clear
          end]
        end
        # 목공 쪽: 아치게이트 · 반매립 벽은 그 자리에서 정면으로 한 장씩, 단열은 평면도 위에 구간 표시 (태그가 원래대로 켜진 지금 찍는다)
        begin
          wl = Read.woodwork(model)
          data['wood'] = Read.wood_marks(wl, geo)
          wl.each_with_index do |it, wi|
            next if %w[insul base mould].include?(it[:kind]) || wi >= 28
            wf = format('wood_%02d.png', wi + 1)
            ok = false
            add << ["목공 '#{it[:name]}' 정면 보기", lambda do
              model.layers.each { |l| l.visible = true if !l.visible? && l.name.to_s.include?('천장') }      # 장면 사진처럼 천장을 닫고 찍는다
              cam = it[:e].nil? || it[:e].valid? ? front_camera(model, it) : nil          # (우물천장 · 묶지 않은 가벽은 묶음이 없다)
              (view.camera = cam; ok = true) if cam
            end]
            add << ["목공 '#{it[:name]}' 캡처", lambda do
              if ok
                bold_lines(model, 2) { shot(view, File.join(dir, wf), 1600, 900, true) }
                data['wood'][wi]['img'] = wf
              end
              st[:layers].each { |l, v| l.visible = v if l.valid? && l.visible? != v }      # 태그를 원래대로
            end]
          end
        rescue StandardError => er
          DabinProposal.log("목공 쪽 준비 오류: #{er.class}: #{er.message}")
        end
        steps.insert(idx + 1, *add) unless add.empty?
      end]
      fx_again = {}          # 같은 소스는 제안서 한 번에 한 번만 새로 찍고, 다른 장면 · 가구 쪽에는 그 사진을 그대로 쓴다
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
          named = nil
          Read.obj_reset if i.zero?          # 소스 찾기는 첫 장면에서 한 번만 새로 한다 (장면마다 나누는 계산을 되풀이하지 않게)
          zd = zone_data(model, view, page.name.to_s, file, pk['note'].to_s, all_lights, named)
          zd['tags'] = []
          zd['fx'] = []
          data['zones'] << zd
          # 이 장면의 소스: 종류마다 하나씩, 그 소스만 따로 보기 좋은 각도로 찍어 장면 사진 아래에 넣는다 — 12개까지
          fxadd = []
          zeye = Geom::Point3d.new(view.camera.eye.x, view.camera.eye.y, view.camera.eye.z)
          fxo = Read.fx_off(model)[page.name.to_s] || []
          Read.zone_sources(model, page.name.to_s).reject { |x| fxo.include?(x[0].to_s) }.each_with_index do |(fname, fe, ftr), fi|
            ff = format('fx_%02d_%02d.png', i + 1, fi + 1)
            fxadd << ["소스 '#{fname.to_s[0, 12]}' 캡처", lambda do
              next unless fe.valid?
              src = Read.fx_cached(model, view, fname.to_s, fe, ftr, fx_again)
              if src
                FileUtils.cp(src, File.join(dir, ff))
                zd['fx'] << { 'name' => fname.to_s, 'img' => ff }
              end
            end]
          end
          steps.insert(idx + 1, *fxadd) unless fxadd.empty?
          # 이 장면에 보이는 설명 자리(아직 다른 장면에 안 들어간 것)를 하나씩 가까이서 찍는다 — 한 장면에 8개까지
          add = []
          tags.each_with_index do |tg, ti|
            next if zd['tags'].size + add.size >= 8          # (핀은 그 자리가 보이는 장면마다 다 넣는다 — 한 장면에 8개까지)
            at = Tags.seen(model, view, tg)
            own = tg['zone'].to_s
            if !own.empty? && model.pages.any? { |q| q.name.to_s == own }
              next unless own == page.name.to_s          # 장면을 골라서 단 설명은 그 장면에만
              at ||= [nil, nil]
            end
            next unless at
            used[ti] = true
            add << [tg, at]
          end
          # 설명은 확대 사진을 찍지 않는다: 장면 그림의 그 자리에 번호만 찍고, 오른쪽 목록에 번호와 내용을 적는다
          add.each { |tg, at| zd['tags'] << ({ 'text' => tg['text'].to_s, 'x' => at[0], 'y' => at[1] }) }
        end]
      end
      # 가구마다 한 쪽: 그 가구만 집 위 허공에 잠깐 복사해 놓고 ① 비스듬히 본 모습 ② 위에서 본 모습(들어간 것의 자리에 번호)을 찍는다
      data['furn'] = []
      codes = info['codes'].is_a?(Hash) ? info['codes'] : {}
      DabinProposal.log('제안서 만들기: 가구 읽기')          # (점검용 기록)
      allf = info['furn'] == false ? [] : Read.furniture(model)
      DabinProposal.log("제안서 만들기: 가구 #{allf.size}개")          # (점검용 기록)
      allf.each { |fu| reusef << fu if fu[:reuse] }
      allf.reject { |fu| fu[:reuse] || Read.film_furn?(fu) }.each_with_index do |fu, fi|
        fd = { 'pid' => fu[:pid], 'note' => ((JSON.parse(model.get_attribute(DICT, 'fnotes', '{}').to_s) rescue {})[fu[:pid].to_s]).to_s, 'kind' => fu[:kind], 'name' => fu[:name], 'door' => fu[:door], 'top' => fu[:top], 'glass' => fu[:glass], 'niche' => fu[:niche], 'wood' => fu[:wood], 'wood2' => fu[:wood2], 'finx' => fu[:finx], 'items' => [] }
        shift = nil; topgeo = nil; isogeo = nil          # (isogeo 도 여기서 먼저 만들어 둬야 '따로 놓기'에서 넣은 값이 '캡처'까지 이어진다)
        insitu = false
        steps << ["가구 '#{fu[:name].to_s[0, 14]}' 따로 놓기", lambda do
          next unless fu[:e].valid?
          bbm = Make.visible_bounds(model)
          # 따로 찍을 자리: 모델에서 멀리 옆·위로 떨어진 곳 (위에서 찍을 때 밑의 실제 집·가구가 비쳐 보이지 않게)
          far = Make.clear_spot(model, Geom::Point3d.new(bbm.max.x + 200_000.0 * MM, bbm.max.y + 200_000.0 * MM, bbm.max.z + 40_000.0 * MM))
          shift = far - fu[:wt].origin
          cp = Make.tmp_add(model, fu[:e].definition, Geom::Transformation.translation(shift) * fu[:wt])
          cp.material = fu[:e].material
          temps << cp
          cbb = Geom::BoundingBox.new; cbb.add(cp.bounds)            # 상판 등 곁의 물건까지 다 들어오게 잰다
          companions(model, fu, shift).each { |x| temps << x; cbb.add(x.bounds) if x.valid? }
          (fu[:mates] || []).each do |mt|                        # 이어 짠 옆 가구도 같이 놓고 찍는다
            c2 = Make.tmp_add(model, mt[:e].definition, Geom::Transformation.translation(shift) * mt[:wt])
            c2.material = mt[:e].material
            ([c2] + companions(model, mt, shift)).each { |x| temps << x; cbb.add(x.bounds) if x.valid? }
          end
          lx = fu[:wt].xaxis; ly = fu[:wt].yaxis
          (ly = fu[:back]; lx = ly * Z_AXIS) if fu[:back]
          lx = Geom::Vector3d.new(lx.x, lx.y, 0); ly = Geom::Vector3d.new(ly.x, ly.y, 0)
          lx = X_AXIS.clone if lx.length.to_f < 1.0e-6
          ly = Y_AXIS.clone if ly.length.to_f < 1.0e-6
          lx.normalize!; ly.normalize!
          sd = set_dir(fu) || fu[:jdir]
          (lx = sd[0]; ly = sd[1]) if sd
          vdir = Geom::Vector3d.new(-0.5 * lx.x + 0.85 * ly.x, -0.5 * lx.y + 0.85 * ly.y, -0.5)      # 앞 오른쪽 위에서 비스듬히
          vdir = sd[2] if sd && sd[2]                                                                  # ㄱ자 하부장 세트는 항상 안쪽에서
          vdir = Geom::Vector3d.new(ly.x, ly.y, 0) if %w[키큰장 중문].include?(fu[:kind])                              # 키큰장은 정면에서
          iso = fit_tight(model, cbb, vdir, Geom::Vector3d.new(0, 0, 1), 16.0 / 9.0)
          isogeo = iso[1, 5]
          view.camera = iso[0]
          topgeo = [cbb, ly, vdir]
          fd['pmark'] = Read.plan_mark(fu, geo)          # 평면도에서의 자리
          if fu[:kind] == '중문'                         # 중문은 따로 떼지 않고, 놓인 자리에서 정면으로 본다 (집 안 배경이 보이게)
            jcam = front_camera(model, { e: fu[:e], wt: fu[:wt] })
            if jcam
              model.layers.each { |l| l.visible = true if !l.visible? && l.name.to_s.include?('천장') }      # 장면 사진처럼 천장을 닫고 찍는다
              view.camera = jcam
              insitu = true
            end
          end
        end]
        spcam = lambda { |sp| view.camera = sp_camera(sp, shift) }
        sps = fu[:specials] || []
        fd['specials'] = []
        steps << ["가구 '#{fu[:name].to_s[0, 14]}' 캡처", lambda do
          next if temps.empty?
          f1 = format('furn_%02d_a.png', fi + 1)
          shot(view, File.join(dir, f1), 1600, 900, true)
          fd['iso'] = f1
          st[:layers].each { |l, v| l.visible = v if l.valid? && l.visible? != v } if insitu      # (중문을 제자리에서 찍느라 켠 천장을 원래대로)
          if fu[:both] && topgeo[2]                        # 앞뒤로 봐야 하는 가구: 반대쪽에서 한 장 더
            dv2 = topgeo[2]
            view.camera = fit_tight(model, topgeo[0], Geom::Vector3d.new(-dv2.x, -dv2.y, dv2.z), Geom::Vector3d.new(0, 0, 1), 16.0 / 9.0)[0]
            f1b = format('furn_%02d_a2.png', fi + 1)
            shot(view, File.join(dir, f1b), 1600, 900, true)
            fd['iso2'] = f1b
          elsif inner?(model, fu) && topgeo[2]             # 붙박이장: 문을 떼고 정면에서 본 안쪽 구성 한 장 더
            fv = Geom::Vector3d.new(topgeo[1].x, topgeo[1].y, 0)          # 똑바로 정면에서 (벽 쪽을 보는 방향)
            fv = Geom::Vector3d.new(topgeo[2].x, topgeo[2].y, 0) if fv.length.to_f < 1.0e-6
            view.camera = fit_tight(model, topgeo[0], fv, Geom::Vector3d.new(0, 0, 1), 16.0 / 9.0)[0]
            f1b = format('furn_%02d_a2.png', fi + 1)
            doors_off(model) { shot(view, File.join(dir, f1b), 1600, 900, true) }
            fd['iso2'] = f1b
            fd['iso2cap'] = '문을 뗀 모습 (내부 구성)'
          elsif fu[:kind] == '중문' && fu[:glass] && topgeo[2] && shift && (gb = Read.glass_box(fu))      # 중문: 유리만 크게 한 장 더
            gc = Geom::BoundingBox.new
            (0..7).each { |i| gc.add(gb.corner(i) + shift) }
            view.camera = fit_tight(model, gc, Geom::Vector3d.new(topgeo[1].x, topgeo[1].y, 0), Geom::Vector3d.new(0, 0, 1), 16.0 / 9.0)[0]          # 똑바로 정면에서
            f1b = format('furn_%02d_a2.png', fi + 1)
            shot(view, File.join(dir, f1b), 1600, 900, true)
            fd['iso2'] = f1b
            fd['iso2cap'] = "유리 확대 · #{fu[:glass][0]}"
          end
          top = fit_tight(model, topgeo[0], Geom::Vector3d.new(0, 0, -1), topgeo[1], 2.6)      # 위에서: 벽 쪽이 위, 앞이 아래
          ctr, right, upv, gw, gh = top[1, 5]
          unless sps.all? { |sp| sp[:manual] }          # 화살표를 그릴 자리가 있게 둘레를 넉넉히 둔다
            top[0].height = top[0].height * 1.5
            gw *= 1.5; gh *= 1.5
          end
          view.camera = top[0]
          fxy = lambda { |q| v = (q + shift) - ctr; [((v % right) / gw + 0.5).round(4), (0.5 - (v % upv) / gh).round(4)] }
          fu[:items].each_with_index do |(type, nm, pos, key), k|
            x, y = fxy.call(pos)
            fd['items'] << { 'no' => k + 1, 'type' => type, 'name' => nm, 'code' => codes["#{fu[:pid]}|#{key}"].to_s, 'x' => x, 'y' => y }
          end
          sps.each_with_index do |sp, k|
            fd['specials'] << { 'ch' => ('A'.ord + k).chr, 'desc' => sp[:desc] }.merge(sp_meta(sp, shift, isogeo, lambda { |q| fxy.call(q) }))
          end
          fd['rearz'] = (fu[:rearz] || []).map { |poly| poly.map { |q| fxy.call(q) } }
        end]
        steps << ["가구 '#{fu[:name].to_s[0, 14]}' 위에서 캡처", lambda do
          next if temps.empty?
          f2 = format('furn_%02d_b.png', fi + 1)
          shot(view, File.join(dir, f2), 1600, 615, true)
          fd['topimg'] = f2
          spcam.call(sps[0]) if sps[0]
        end]
        sps.each_with_index do |sp, k|
          steps << ["가구 특이사항 #{('A'.ord + k).chr} 캡처", lambda do
            next if temps.empty?
            f3 = format('furn_%02d_s%d.png', fi + 1, k + 1)
            shot(view, File.join(dir, f3), 780, 520, true)
            fd['specials'][k]['img'] = f3 if fd['specials'][k]
            spcam.call(sps[k + 1]) if sps[k + 1]
          end]
        end
        steps << ["가구 '#{fu[:name].to_s[0, 14]}' 치우기", lambda do
          data['furn'] << fd if fd['iso']
          Make.tmp_erase(model, temps)
          temps.clear
        end]
        # 가구 안에 붙어 있는 소스 보관함 제품: 장면 쪽과 같은 모습으로 하나씩 따로 찍어 가구 쪽에도 넣는다 (같은 제품은 한 번만)
        steps << ["가구 '#{fu[:name].to_s[0, 14]}' 소스 사진", lambda do
          fd['fxs'] = []
          seen = {}
          fu[:items].each_with_index do |it, k|
            next unless it[7] && it[5].respond_to?(:valid?) && it[5].valid?
            nm = it[1].to_s.empty? ? it[0].to_s : it[1].to_s
            next if seen[nm] || fd['fxs'].size >= 8
            seen[nm] = true
            ff = format('ffx_%s_%02d.png', fu[:pid].to_s.gsub(/[^0-9A-Za-z]/, ''), k + 1)
            src = Read.fx_cached(model, view, nm, it[5], it[6], fx_again)
            if src
              FileUtils.cp(src, File.join(dir, ff))
              fd['fxs'] << { 'name' => nm, 'img' => ff }
            end
          end
        end]
      end
      # 따로 놓인 가전: 종류마다 그 물건만 따로 찍는다 (한 쪽에 모아 품번과 함께)
      data['appl'] = []
      [].each_with_index do |(an, ae, awt, acnt), ai|          # (가전 쪽은 뺐다 — 가전은 찍지도 않고 쪽도 만들지 않는다)
        af = format('appl_%02d.png', ai + 1)
        steps << ["가전 '#{an.to_s[0, 14]}' 따로 놓기", lambda do
          next unless ae.valid?
          bbm = Make.visible_bounds(model)
          far = Geom::Point3d.new(bbm.center.x, bbm.center.y, bbm.max.z + 40_000.0 * MM)
          cp = Make.tmp_add(model, ae.definition, Geom::Transformation.translation(far - awt.origin) * awt)
          temps << cp
          c = cp.bounds.center
          dg = [cp.bounds.diagonal.to_f, 30.0 * MM].max
          v = Geom::Vector3d.new(-0.6, -0.7, 0.42); v.length = dg * 1.7
          cam = Sketchup::Camera.new(c.offset(v), c, Z_AXIS)
          cam.perspective = true
          cam.fov = 30.0
          view.camera = cam
        end]
        steps << ["가전 '#{an.to_s[0, 14]}' 캡처", lambda do
          unless temps.empty?
            shot(view, File.join(dir, af), 520, 416, true)
            data['appl'] << { 'name' => an, 'n' => acnt, 'img' => af, 'code' => codes["appl|#{an}"].to_s }
          end
          Make.tmp_erase(model, temps)
          temps.clear
        end]
      end
      steps << ['되돌리기 · 제안서 쓰기', lambda do
        restore.call
        if (lg = DabinProposal.logo)
          begin
            FileUtils.cp(lg, File.join(dir, "logo#{File.extname(lg).downcase}"))
            data['logo'] = "logo#{File.extname(lg).downcase}"
          rescue StandardError => er
            DabinProposal.log("로고 복사 오류: #{er.class}: #{er.message}")
          end
        end
        File.open(File.join(dir, '제안서.html'), 'w:UTF-8') { |f| f.write(Html.build(data)) }
        File.open(File.join(dir, 'data.json'), 'w:UTF-8') { |f| f.write(JSON.pretty_generate(data)) }
      end]
      busy = false
      DabinProposal.log("시작: #{dir} | 단계 #{steps.size} 장면 #{picked.size}")
      @timer = UI.start_timer(0.4, true) do
        next if busy
        busy = true
        begin
          if idx >= steps.size
            UI.stop_timer(@timer); @timer = nil
            @tag_count = [used.size, tags.size]
            @furn_shots = {}
            (data['furn'] || []).each { |x| @furn_shots[x['pid'].to_s] = [x['iso'], x['topimg']] }
            @zone_made = {}
            data['zones'].each { |z| @zone_made[z['name'].to_s] = { 'fins' => z['fins'], 'lights' => z['lights'], 'prods' => z['prods'], 'reuse' => z['reuse'], 'fx' => z['fx'] } }
            @light_shots = {}
            ((data['lights'] || {})['shots'] || []).each { |x| @light_shots["#{x['kind']}|#{x['name']}"] = x['img'] }
            DabinProposal.log("끝: 구역 #{data['zones'].size} 조명 #{(data['lights'] || {})['items'].to_a.size} 설명 #{used.size}/#{tags.size}")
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
    def self.zone_data(model, view, name, file, note, all_lights, named = nil)
      vis = Read.visible(model, view, named)
      lv = Read.lights_in_view(model, view, all_lights)
      fins, reuse = fins_of(vis)
      prods = vis[:prod].reject { |c, _, _| c == '조명' }
      prods.each { |c, n, _| reuse << [c, clean_reuse(n)] if Read.reuse_word?(n) }
      return { 'name' => name, 'img' => file, 'note' => note, 'fins' => fins,
               'lights' => lv.select { |l| l[1].to_s == 'cove' }.map { |l| [l[6]['no'], l[7].to_s, (l[6]['len'].to_f / 1000.0).round(1)] },
               'prods' => [], 'reuse' => reuse.uniq { |r| r[0, 2] } }
    end

    # 화면에서 읽은 것 → [마감재 줄들, 재사용 줄들]
    def self.fins_of(vis)
      min = [(vis[:total] * 0.004).ceil, 2].max
      # 재사용 항목의 번호를 찍을 자리: 그것이 화면에 닿은 자리들의 한가운데에 가장 가까운, 실제로 닿은 자리 → [x, y] (0~1) 또는 [nil, nil]
      spot = lambda do |k|
        a = (vis[:pos] || {})[k] || []
        next [nil, nil] if a.empty?
        mx = a.sum { |q| q[0] } / a.size; my = a.sum { |q| q[1] } / a.size
        q = a.min_by { |p| (p[0] - mx)**2 + (p[1] - my)**2 }
        [q[0].round(4), q[1].round(4)]
      end
      fins = []; reuse = vis[:reuse].map { |n| ['', clean_reuse(n)] + spot.call([:n, n]) }
      vis[:fin].sort_by { |_, n| -n }.each do |(surf, mname), n|
        if surf == '유리파티션' || surf == '거울'          # 유리파티션 · 거울은 화면에 조금만 잡혀도 적는다
          fins << { 'surf' => surf, 'kind' => (surf == '거울' ? '거울' : '유리'), 'name' => mname, 'rgb' => vis[:rgb][[surf, mname]] }
          next
        end
        next if n < (%w[걸레받이 몰딩].include?(surf) ? 1 : min)          # 걸레받이 · 몰딩은 가늘어서 화면에 조금만 잡혀도 적는다
        next if mname.start_with?('다빈') || mname =~ /\A(IB60_|R4_|TA253)/        # 루비가 만든 재질은 제품 쪽에서 다룬다
        next if DabinProposal.no_name_mat?(mname)                               # 이름 없는 재질은 어디에도 적지 않는다
        kind, show = DabinProposal.finish(mname)
        kind ||= '타일' if (vis[:tile] || {})[[surf, mname]]
        if kind == '재사용'
          # 재질 이름이 "재사용"(재사용1 …) 이면 칠한 면마다 한 줄: 바닥 → "기존 바닥 그대로"
          row = if Read.skip_word?(mname)          # 미시공 재질: "미시공 구역" 한 줄 (다른 색 번호)
                  more = mname.gsub('미시공', '').gsub(/\A[\s_\-·\d]+|[\s_\-·]+\z/, '').sub(/\A구역\s*/, '').sub(/\A[\s\d]+\z/, '')
                  [surf, more.empty? ? '미시공 구역' : "미시공 구역 · #{more}"]
                elsif Read.work_word?(mname)       # 시공 부위 재질: "시공 부위" 한 줄 (파란 번호)
                  more = mname.sub(/시공\s*부위/, '').gsub(/\A[\s_\-·\d]+|[\s_\-·]+\z/, '')
                  [surf, more.empty? ? '시공 부위' : "시공 부위 · #{more}"]
                else
                  lab = clean_reuse(show)
                  # 재질 이름이 "재사용" 뿐이거나 "재사용 걸레받이"처럼 그 자리 이름만 덧붙인 것이면 "기존 걸레받이 그대로"로 적는다
                  [surf, Read.reuse_bare?(show) || lab.delete(' ') == surf.delete(' ') ? "기존 #{surf} 그대로" : lab]
                end + spot.call([:f, surf, mname])
          reuse << row unless reuse.any? { |r| r[0, 2] == row[0, 2] }
        elsif kind
          fins << { 'surf' => surf, 'kind' => kind, 'name' => show, 'rgb' => vis[:rgb][[surf, mname]] }
        elsif n >= vis[:total] * 0.03 && !DabinProposal.no_name_mat?(mname)
          fins << { 'surf' => surf, 'kind' => '', 'name' => mname, 'rgb' => vis[:rgb][[surf, mname]] }
        end
      end
      # 표의 순서: 종류별로 모아서(타일 → 석재 → 도배 → 마루 · 장판 → 페인트 → 필름 → 나머지), 같은 종류 안에서는 벽 → 바닥 → 천장 → 나머지. 같은 자리끼리는 많이 보이는 것부터 (원래 순서)
      ko = %w[타일 석재 도배 마루 장판 페인트 필름 목재 유리 거울]
      so = %w[벽 바닥 천장]
      fins = fins.each_with_index.sort_by { |f, i| [ko.index(f['kind'].to_s) || ko.size, so.index(f['surf'].to_s) || so.size, i] }.map(&:first)
      [fins, reuse]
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
              'line' => ['라인조명', '#d9a400'], 'rail' => ['마그네틱', '#3a3f47'], 'cove' => ['간접등', '#f2a900'], 'pend' => ['펜던트', '#c2507a'] }.freeze

    def self.e(s)
      DabinProposal.esc(s)
    end

    # 조명 수량표에 쓰는 짧은 이름: 제품명은 사진 아래에 있으니 표에는 "3인치 원형" 정도만
    # 조명 수량 표의 "크기" 칸에 적을 말: 옆의 "종류" 칸에 이미 있는 말(라인조명 · 마그네틱 · 펜던트 · 멀티 매입등)은 빼고 나머지만 적는다
    WORD = { 'line' => /(매입\s*)?라인\s*조명/, 'rail' => /마그네틱(\s*레일)?/, 'pend' => /(LED\s*)?펜던트/, 'multi' => /(사각\s*)?멀티\s*매입등/ }.freeze unless defined?(WORD)
    def self.short(name, kind = nil)
      nm = name.to_s
      if WORD[kind.to_s]
        t = nm.sub(WORD[kind.to_s], ' ').sub(/\s*\(.*\)\s*\z/, '').gsub(/\s+/, ' ').strip
        return t unless t.empty?
      end
      t = [nm[/\d+(?:\.\d+)?\s*인치/], nm[/사각|원형/], nm[/집중형|확산형/]].compact.join(' ')          # (다운라이트는 집중형 · 확산형도 적는다)
      t.empty? ? nm.sub(/\s*\(.*\)\s*\z/, '') : t
    end

    def self.circ(n)
      n.to_i >= 1 && n.to_i <= 20 ? [0x2460 + n.to_i - 1].pack('U') : "(#{n})"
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
      %(<div class="foot"><span>#{e(d['company'] || '다빈인테리어')} · 작성일 #{e(d['date'])}</span><span class="warn">#{NOTICE}</span><span class="pg">#{no} / #{total}</span></div>)
    end

    def self.zone(d, z, no, total)
      fins = z['fins'].map { |f| %(<tr><td class="g">#{e(f['surf'])}</td><td>#{f['kind'].to_s.empty? ? '<span class="un">종류 미지정</span>' : e(f['kind'])}</td><td>#{e(f['name'])}</td><td>#{chip(f['rgb'])}</td></tr>) }.join
      lights = z['lights'].map { |no, tmp, len| %(<tr><td class="g">간접등 #{circ(no)}</td><td>#{tmp.to_s.empty? ? '—' : e(tmp)}</td><td class="n">#{len}m</td></tr>) }.join
      prods = z['prods'].map { |k, n, c| %(<tr><td class="g">#{e(k)}</td><td>#{e(n)}</td><td class="n">#{c}</td></tr>) }.join
      rl = z['reuse'] || []
      reuse = rl.each_with_index.map { |(k, n), ri| sk = n.to_s.start_with?('미시공'); wk = n.to_s.start_with?('시공 부위'); %(<tr class="re"><td class="g" style="white-space:nowrap"><b class="rn#{sk ? ' sk' : (wk ? ' wk' : '')}">#{ri + 1}</b>#{e(k)}</td><td>#{e(n)}</td><td>#{sk ? '미시공' : (wk ? '시공' : '재사용')}</td></tr>) }.join
      rdot = lambda { |on_sub| rl.each_with_index.map { |r, ri| r[2].nil? || (r[4] ? true : false) != on_sub ? '' : %(<i class="tg re#{r[1].to_s.start_with?('미시공') ? ' sk' : (r[1].to_s.start_with?('시공 부위') ? ' wk' : '')}" style="left:#{(r[2].to_f * 100).round(2)}%;top:#{(r[3].to_f * 100).round(2)}%">#{ri + 1}</i>) }.join }
      none = '<tr><td colspan="4" class="none">이 장면에서 읽힌 것이 없습니다</td></tr>'
      sub = z['sub']
      stg = sub ? (sub['tags'] || []) : []
      tg = z['tags'] || []
      smarks = stg.each_with_index.map { |t, k| t['x'].nil? ? '' : %(<i class="tg" style="left:#{(t['x'].to_f * 100).round(2)}%;top:#{(t['y'].to_f * 100).round(2)}%">#{tg.size + k + 1}</i>) }.join
      marks = tg.each_with_index.map { |t, k| t['x'].nil? ? '' : %(<i class="tg" style="left:#{(t['x'].to_f * 100).round(2)}%;top:#{(t['y'].to_f * 100).round(2)}%">#{k + 1}</i>) }.join
      tagrow = ''                                  # (확대 사진 줄은 없앴다 — 번호와 내용은 오른쪽 '설명' 표에)
      tagtb = (tg + stg).empty? ? '' : %(<h2>설명</h2><table><tr><th style="width:12mm">번호</th><th>내용</th></tr>#{(tg + stg).each_with_index.map { |t, k| %(<tr><td class="g">#{circ(k + 1)}</td><td>#{e(t['text'])}</td></tr>) }.join}</table>)
      fxl = z['fx'] || []
      fper = fxl.size <= 8 ? 4 : fxl.size <= 10 ? 5 : 7          # 조명 배치도의 등기구 사진과 같은 크기
      fxw = 160.0
      fxcard = lambda { |x, w, h| %(<div class="fxc" style="width:#{w}mm"><div class="fi" style="height:#{h}mm"><img src="#{e(x['img'])}"></div><p>#{e(x['name'])}</p></div>) }
      fxrow = fxl.empty? ? '' : %(<div class="fx">#{fxl.map { |x| fxcard.call(x, ((fxw - (fper - 1) * 2.5) / fper - 0.05).round(2), (fper == 4 ? 22 : fper == 5 ? 19 : 16)) }.join}</div>)
      fxright = ''; fxband = ''; wideband = false
      if sub && !fxl.empty?
        # 둘째 사진이 있는 쪽: 소스 사진은 오른쪽 칸 표 아래에 한 줄 4개씩 놓는다.
        #   자리가 모자라 아래로 잘릴 때만: 첫 사진 높이 안에 들어가는 줄까지만 오른쪽 칸에 두고, 나머지는 둘째 사진 바로 옆에서 시작해 쪽 오른쪽 끝까지 길게 놓는다 (한 줄 7개)
        est = 12 + 11 * z['fins'].size + (rl.empty? ? 0 : 12 + 7 * rl.size) + ((tg + stg).empty? ? 0 : 12 + 7 * (tg + stg).size)
        rowh = 33.0
        first = if est + (fxl.size / 4.0).ceil * rowh <= 140.0 then fxl
                else fxl.first([((88.0 - est) / rowh).floor, 0].max * 4)
                end
        rest = fxl.drop(first.size)
        fxright = first.empty? ? '' : %(<div class="fx">#{first.map { |x| fxcard.call(x, 25.1, 17) }.join}</div>)
        wide = est <= 86.0                        # 오른쪽 표가 첫 사진 높이 안에서 끝날 때만 쪽 오른쪽 끝까지 쓴다 (표가 길면 표 위에 겹친다)
        bw = wide ? 179.0 : 65.0
        bper = wide ? (rest.size <= 14 ? 7 : 9) : (rest.size <= 8 ? 4 : rest.size <= 10 ? 5 : 6)
        bh = wide ? (bper == 7 ? 14 : 11) : (bper == 4 ? 10 : 8)
        fxband = rest.empty? ? '' : %(<div class="fx fxb" style="width:#{bw}mm">#{rest.map { |x| fxcard.call(x, ((bw - (bper - 1) * 2.5) / bper - 0.05).round(2), bh) }.join}</div>)
        wideband = wide && !rest.empty?
      end
      note = z['note'].to_s.strip.empty? ? '' : %(<div class="note"><b>고객 요청 · 설명</b><p>#{e(z['note']).gsub("\n", '<br>')}</p></div>)
      <<-PAGE
<div class="page">#{head(d, z['name'], no, total)}
<div class="body"><div class="left#{wideband ? ' ov' : ''}"><div class="shot"><span class="cap">#{e(z['name'])}#{sub ? '-1' : ''}</span><img src="#{e(z['img'])}">#{marks}#{rdot.call(false)}</div>#{sub ? %(<div class="subrow"><div class="shot sub"><span class="cap">#{e(sub['name'])}</span><img src="#{e(sub['img'])}">#{smarks}#{rdot.call(true)}</div>#{fxband}</div>#{note.sub('class="note"', 'class="note cmp"')}) : "#{tagrow}#{fxrow}#{fxrow.empty? ? note : ''}"}</div>
<div class="right">
<h2>마감재</h2><table><tr><th>면</th><th>종류</th><th>자재명</th><th>색</th></tr>#{fins.empty? ? none : fins}</table>
#{reuse.empty? ? '' : %(<h2 class="re">재사용 목록</h2><table><tr><th class="re">구분</th><th class="re">항목</th><th class="re">비고</th></tr>#{reuse}</table>)}
#{tagtb}
#{fxright}
#{fxrow.empty? || sub ? '' : note}
</div></div>#{foot(d, no, total)}</div>
      PAGE
    end

    # 가구 쪽 오른쪽 칸에 들어갈 것들의 높이(mm)를 어림해서, 넘치면 특이사항을 왼쪽으로 옮길지·위치 그림 폭을 얼마로 할지 정한다.
    #   돌려주는 값: [특이사항 자리(nil = 오른쪽 그대로 / :pair = 위에서 본 모습 밑 / :single = 위에서 본 모습 옆), 위치 그림 폭 %(nil = 위치 뺌)]
    #   (미리보기 창의 furnLay 와 같은 계산 — 한쪽을 바꾸면 다른 쪽도 같이)
    def self.furn_layout(nfin, nsp, nfx, note, has_pm, pmw, shape)
      fin = nfin > 0 ? 14.0 + 9.5 * nfin : 0.0
      sper = [3, 5, 6].include?(nsp) ? 3 : 2
      sph = nsp <= 2 ? 33 : (nsp == 4 ? 25 : 22)
      rows = (nsp / sper.to_f).ceil
      sp = nsp > 0 ? 11.0 + rows * (sph + 9.4) + (rows - 1) * 2.5 : 0.0
      fr = (nfx / 4.0).ceil
      fx = nfx > 0 ? 3.0 + fr * 27.5 + (fr - 1) * 2.5 : 0.0
      nt = note.strip.empty? ? 0.0 : 14.5 + 5.6 * note.strip.split("\n").map { |l| [(l.size / 30.0).ceil, 1].max }.inject(0, :+)
      pmh = lambda { |w| has_pm ? 12.5 + 109.0 * w / 100.0 / ASP_PLAN : 0.0 }
      return [nil, pmw] if fin + sp + fx + nt + pmh.call(pmw) <= 160.0
      mode = nil
      if nsp > 0 && shape
        mode = shape if shape == :pair ? nsp <= 6 : nsp <= 4
      end
      rest = fin + (mode ? 0.0 : sp) + fx + nt
      return [mode, pmw] unless has_pm
      w = (mode ? [100, 72, 52] : [pmw, 72, 52].uniq.select { |x| x <= pmw }).find { |x| rest + pmh.call(x) <= 160.0 }
      [mode, w]
    end
    ASP_PLAN = 1.7 unless defined?(ASP_PLAN)          # 평면도 그림의 가로:세로 (Make::ASP 와 같은 값)

    def self.furn(d, f, no, total)
      its = f['items'] || []
      marks = its.map { |t| %(<i class="tg" style="left:#{(t['x'].to_f * 100).round(2)}%;top:#{(t['y'].to_f * 100).round(2)}%">#{t['no']}</i>) }.join
      doors = f['finx'].is_a?(Array) ? f['finx'].map { |nm, m| ["도어 색상 · #{nm}", m] } : [[f['kind'] == '가구' ? '주 색상' : (f['kind'] == '중문' ? '프레임 색상' : '도어 색상'), f['door']]]
      fin = (doors + [['유리', f['glass']], ['상판 색상', f['top']], ['오픈장 · 우드 칸 색상', f['niche']], ['포인트 색상', f['wood']], ['포인트 색상 2', f['wood2']]]).map do |lb, m|
        m ? %(<tr><td class="g">#{lb}</td><td>#{e(m[0])}</td><td>#{chip(m[1])}</td></tr>) : ''
      end.join
      sps = f['specials'] || []
      vw = 260.0; vh = 100.0
      svg = sps.select { |sp| sp['poly'] }.map do |sp|
        poly = sp['poly'].map { |x, y| "#{(x * vw).round(1)},#{(y * vh).round(1)}" }.join(' ')
        cl = lambda { |v| [[v, 0.03].max, 0.97].min }
        ax, ay = cl.call(sp['from'][0]) * vw, cl.call(sp['from'][1]) * vh
        bx, by = cl.call(sp['to'][0]) * vw, cl.call(sp['to'][1]) * vh
        dx = bx - ax; dy = by - ay; ln = Math.sqrt(dx * dx + dy * dy)
        next %(<polygon points="#{poly}" class="hl"/>) if ln < 1.0
        ux = dx / ln; uy = dy / ln
        tx = bx; ty = by          # 화살촉 끝 = 자리 바로 앞
        hx = tx - ux * 5.0; hy = ty - uy * 5.0
        head = "#{tx.round(1)},#{ty.round(1)} #{(hx - uy * 2.6).round(1)},#{(hy + ux * 2.6).round(1)} #{(hx + uy * 2.6).round(1)},#{(hy - ux * 2.6).round(1)}"
        %(<polygon points="#{poly}" class="hl"/><line x1="#{ax.round(1)}" y1="#{ay.round(1)}" x2="#{hx.round(1)}" y2="#{hy.round(1)}" class="ar"/><polygon points="#{head}" class="ah"/>)
      end.join
      rz = (f['rearz'] || []).map { |poly| %(<polygon points="#{poly.map { |x, y| "#{(x * vw).round(1)},#{(y * vh).round(1)}" }.join(' ')}" fill="url(#rzh)" stroke="#1f66d1" stroke-width=".5"/>) }.join
      svg = %(<defs><pattern id="rzh" width="3.2" height="3.2" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><line x1="0" y1="0" x2="0" y2="3.2" stroke="#1f66d1" stroke-width=".9"/></pattern></defs>#{rz}) + svg unless rz.empty?
      svg = %(<svg class="sv" viewBox="0 0 260 100" preserveAspectRatio="none">#{svg}</svg>) unless svg.empty?
      letters = sps.select { |sp| sp['from'] }.map { |sp| %(<i class="lt2" style="left:#{([[sp['from'][0], 0.03].max, 0.97].min * 100).round(2)}%;top:#{([[sp['from'][1], 0.06].max, 0.94].min * 100).round(2)}%">#{sp['ch']}</i>) }.join
      iletters = sps.select { |sp| sp['ix'] }.map { |sp| %(<i class="lt2" style="left:#{([[sp['ix'], 0.02].max, 0.98].min * 100).round(2)}%;top:#{([[sp['iy'], 0.03].max, 0.97].min * 100).round(2)}%">#{sp['ch']}</i>) }.join
      sper = [3, 5, 6].include?(sps.size) ? 3 : 2
      sph = sps.size <= 2 ? 33 : (sps.size == 4 ? 25 : 22)
      spc = sps.map { |sp| %(<div class="spc" style="width:calc(#{(100.0 / sper).round(2)}% - #{sper == 3 ? 1.7 : 1.25}mm)"><div class="spi" style="height:#{sph}mm"><b class="lb">#{sp['ch']}</b>#{sp['img'] ? %(<img src="#{e(sp['img'])}">) : ''}</div><p>#{e(sp['desc'])}</p></div>) }.join
      pm = f['pmark']
      pmw = sps.empty? ? 100 : (sps.size <= 2 ? 72 : 52)          # 오른쪽 칸에 다른 것이 많으면 작게
      # 오른쪽 칸(높이 160)이 넘칠 때만: 특이사항을 왼쪽 아래로 옮긴다 — 사진이 두 장(앞·뒤)인 쪽은 '위에서 본 모습' 밑에 한 줄로,
      #   사진이 한 장인 쪽은 '위에서 본 모습'을 줄이고 그 옆에. 그래도 넘치면 위치 그림을 줄이고, 그래도 안 되면 위치를 뺀다
      pm_ok = pm.is_a?(Hash) && pm['polys'].is_a?(Array) && !d['plan'].to_s.empty?
      left_pm = pm_ok && !(f['kind'] == '중문' || f['iso2cap'])          # 위치 그림은 왼쪽 아래(사선 사진 밑)에 넣는다. 붙박이장(내부 구성)·중문은 오른쪽 칸 그대로
      has_pm = pm_ok && !left_pm
      spmode = nil
      lay = Html.furn_layout(fin.scan('<tr>').size, sps.size, (f['fxs'] || []).size, f['note'].to_s, has_pm, pmw,
                             f['kind'] == '중문' || f['iso2cap'] ? nil : (f['iso2'] ? :pair : :single))
      spmode = lay[0]; pmw = lay[1]; has_pm = false if lay[1].nil?
      if spmode == :pair
        cw = [(160.0 - 2.5 * (sps.size - 1)) / sps.size, 45.0].min.round(2)
        spl = sps.map { |sp| %(<div class="spc" style="width:#{cw}mm"><div class="spi" style="height:#{sps.size <= 4 ? 26 : 22}mm"><b class="lb">#{sp['ch']}</b>#{sp['img'] ? %(<img src="#{e(sp['img'])}">) : ''}</div><p>#{e(sp['desc'])}</p></div>) }.join
        spl = %(<h2 class="sp2" style="margin-top:3mm">특이사항 <small>사진의 같은 글자 자리를 가까이서 본 모습</small></h2><div class="sps">#{spl}</div>)
      elsif spmode == :single
        spl = sps.map { |sp| %(<div class="spc"><div class="spi" style="height:#{sps.size <= 2 ? 30 : 18}mm"><b class="lb">#{sp['ch']}</b>#{sp['img'] ? %(<img src="#{e(sp['img'])}">) : ''}</div><p>#{e(sp['desc'])}</p></div>) }.join
        spl = %(<div style="flex:1;min-width:0"><h2 class="sp2" style="margin-top:0">특이사항</h2><div class="sps">#{spl}</div></div>)
      end
      spc = '' if spmode
      pmap = if has_pm
               polys = pm['polys'].map { |poly| %(<polygon points="#{poly.map { |x, y| "#{(x.to_f * 100).round(2)},#{(y.to_f * 100).round(2)}" }.join(' ')}" class="pmk"/>) }.join
               %(<h2 class="pmh">위치 <small>평면도에서 이 가구의 자리</small></h2><div class="pm" style="width:#{pmw}%"><img src="#{e(d['plan'])}"><svg viewBox="0 0 100 100" preserveAspectRatio="none">#{polys}</svg><i class="pmr" style="left:#{(pm['x'].to_f * 100).round(2)}%;top:#{(pm['y'].to_f * 100).round(2)}%"></i></div>)
             else
               ''
             end
      pml = if left_pm
              polys = pm['polys'].map { |poly| %(<polygon points="#{poly.map { |x, y| "#{(x.to_f * 100).round(2)},#{(y.to_f * 100).round(2)}" }.join(' ')}" class="pmk"/>) }.join
              %(<div style="#{spmode == :single ? 'width:96mm;flex:none' : 'width:112mm;margin-top:3mm'}"><h2 class="pmh" style="margin-top:0">위치 <small>평면도에서 이 가구의 자리</small></h2><div class="pm"><img src="#{e(d['plan'])}"><svg viewBox="0 0 100 100" preserveAspectRatio="none">#{polys}</svg><i class="pmr" style="left:#{(pm['x'].to_f * 100).round(2)}%;top:#{(pm['y'].to_f * 100).round(2)}%"></i></div></div>)
            else
              ''
            end
      rows = its.map { |t| %(<tr><td class="g"><b class="nb">#{t['no']}</b>#{e(t['type'])}</td><td>#{e(t['name'])}</td><td>#{t['code'].to_s.strip.empty? ? '<span class="un">—</span>' : e(t['code'])}</td></tr>) }.join
      <<-PAGE
<div class="page">#{head(d, "가구 · #{f['name']}", no, total)}
<div class="body"><div class="left">#{f['iso2'] && !f['iso2cap'] ? %(<div class="fa2"><div class="fa"><span class="cap2">#{f['iso2cap'] ? '문을 닫은 모습' : '앞에서 본 모습'}</span><img src="#{e(f['iso'])}">#{iletters}</div><div class="fa"><span class="cap2">#{e(f['iso2cap'] || '뒤에서 본 모습')}</span><img src="#{e(f['iso2'])}"></div></div>) : %(<div class="fa"><img src="#{e(f['iso'])}">#{iletters}</div>)}
#{f['iso2cap'] ? %(<div class="fa" style="width:118mm;margin-top:3mm"><span class="cap2">#{e(f['iso2cap'])}</span><img src="#{e(f['iso2'])}"></div>) : (f['kind'] == '중문' ? '' : %(#{spmode == :single ? '<div style="display:flex;gap:3mm;margin-top:4mm;align-items:flex-start">' : ''}#{pml}#{spmode == :single ? "#{spl}</div>" : (spmode == :pair ? spl : '')}))}</div>
<div class="right">
#{fin.empty? ? '' : %(<h2>마감</h2><table><tr><th>구분</th><th>자재명</th><th>색</th></tr>#{fin}</table>)}
#{spc.empty? ? '' : %(<h2 class="sp2">특이사항 <small>사진의 같은 글자 자리를 가까이서 본 모습</small></h2><div class="sps">#{spc}</div>)}
#{(f['fxs'] || []).empty? ? '' : %(<div class="fx">#{f['fxs'].map { |x| %(<div class="fxc" style="width:24.5mm"><div class="fi" style="height:18mm"><img src="#{e(x['img'])}"></div><p>#{e(x['name'])}</p></div>) }.join}</div>)}
#{f['note'].to_s.strip.empty? ? '' : %(<div class="note"><b>고객 요청 · 설명</b><p>#{e(f['note']).gsub("\n", '<br>')}</p></div>)}
#{pmap}
</div></div>#{foot(d, no, total)}</div>
      PAGE
    end

    def self.appl(d, list, no, total)
      cards = list.map { |a| %(<div class="fxc" style="width:38mm"><div class="fi" style="height:30mm"><img src="#{e(a['img'])}"></div><p>#{e(a['name'])}</p></div>) }.join
      rows = list.map { |a| %(<tr><td>#{e(a['name'])}</td><td>#{a['code'].to_s.strip.empty? ? '<span class="un">—</span>' : e(a['code'])}</td><td class="n">#{a['n']}</td></tr>) }.join
      <<-PAGE
<div class="page">#{head(d, '가전', no, total)}
<div class="body"><div class="left"><div class="fx" style="margin-top:0">#{cards}</div></div>
<div class="right"><h2 class="et">가전 목록</h2><table><tr><th class="et">이름</th><th class="et">품번</th><th class="et r">수량</th></tr>#{rows}</table></div></div>#{foot(d, no, total)}</div>
      PAGE
    end

    # 이어 찍은 반대편 장면('이름 N-2')은 따로 쪽을 만들지 않고 '이름 N' 쪽의 왼쪽 아래에 작게 넣는다. 목록(마감재·재사용·소스·설명)은 그 한 쪽에 합친다
    # 목공 쪽: 작업 하나에 한 쪽 — 왼쪽 위에 그 작업을 정면에서 본 큰 사진(장면 쪽 사진과 같은 크기), 그 밑에 평면도의 자리(번호), 오른쪽에 색상표.
    #   단열은 맨 뒤 한 쪽: 전체 평면도에 구간마다 번호를 붙이고, 밑에 번호별로 어디인지 적는다. 치수·길이는 적지 않는다
    WOOD_PLAN = [['insul', '단열', '#e0679a', '#b83a72'], ['base', '걸레받이', '#ff1a1a', '#d40000'], ['mould', '몰딩', '#1a4dff', '#0030d0']].freeze unless defined?(WOOD_PLAN)

    def self.wood_shots(list)
      list.select { |w| w['img'] && !%w[insul base mould].include?(w['kind']) }
    end

    def self.wood_count(list)
      wood_shots(list).size + WOOD_PLAN.count { |k, _n, _c, _d| list.any? { |w| w['kind'] == k } }
    end

    def self.wood_title(list, w)
      same = wood_shots(list).select { |q| q['name'] == w['name'] }
      "목공 · #{w['name']}#{same.size > 1 ? " #{same.index(w) + 1}" : ''}"
    end

    def self.wood_pages(d, list, no0, total)
      pink = '#e0679a'; blue = '#1f66d1'
      shots = wood_shots(list)
      dot = lambda { |w, col, on| w['x'] ? %(<i style="position:absolute;left:#{(w['x'] * 100).round(2)}%;top:#{(w['y'] * 100).round(2)}%;width:#{on ? 5.4 : 4.0}mm;height:#{on ? 5.4 : 4.0}mm;margin:-#{on ? 2.7 : 2.0}mm 0 0 -#{on ? 2.7 : 2.0}mm;border-radius:50%;background:#{on ? col : '#aab4c3'};color:#fff;font-style:normal;font-weight:bold;font-size:#{on ? 3.2 : 2.5}mm;line-height:#{on ? 5.4 : 4.0}mm;text-align:center;border:.25mm solid #fff;z-index:#{on ? 3 : 2}">#{w['no']}</i>) : '' }
      pages = shots.each_with_index.map do |w, k|
        nums = shots.map { |q| dot.call(q, blue, q.equal?(w)) }.join
        rows = (w['fins'] || []).map do |lab, fin|
          ft = fin.is_a?(Array) ? "#{e(fin[0])} #{chip(fin[1])}" : (fin.to_s.empty? ? '—' : e(fin))
          %(<tr><td class="g">#{e(lab)}</td><td>#{ft}</td></tr>)
        end.join
        rows = %(<tr><td class="g">#{e(w['name'])}</td><td>—</td></tr>) if rows.empty?
        <<-PAGE
<div class="page">#{head(d, wood_title(list, w), no0 + k, total)}
<div class="body"><div class="left"><div class="shot"><img src="#{e(w['img'])}"><span style="position:absolute;left:2.5mm;top:2.2mm;background:rgba(20,24,30,.78);color:#fff;font-size:3.4mm;padding:.8mm 3mm;border-radius:3mm;font-weight:bold">#{w['no']} · #{e(w['name'])}</span></div>
<div class="lmap" style="width:108mm;margin-top:3mm"><img src="#{e(d['plan'])}" style="opacity:.8">#{nums}</div></div>
<div class="right slim"><h2 style="margin-top:0;border-color:#{blue}">색상</h2><table><tr><th style="background:#1b4f9c">항목</th><th style="background:#1b4f9c">색상</th></tr>#{rows}</table>
<p style="font-size:2.9mm;color:#6a7280;margin:3mm 0 0">아래 평면도의 파란 번호 #{w['no']} 이 이 작업의 자리입니다.</p></div></div>#{foot(d, no0 + k, total)}</div>
        PAGE
      end
      ino = no0 + shots.size
      WOOD_PLAN.each do |k, nm, col, dark|
        its = list.select { |w| w['kind'] == k }
        next if its.empty?
        pg = lambda { |pl| %(<polygon points="#{pl.map { |x, y| "#{(x * 100).round(2)},#{(y * 100).round(2)}" }.join(' ')}" fill="#{col}" fill-opacity="#{k == 'insul' ? '.8' : '1'}" stroke="#{k == 'insul' ? dark : col}" stroke-width="#{k == 'insul' ? '.9mm' : '1.6mm'}" vector-effect="non-scaling-stroke"/>) }
        polys = its.flat_map { |w| (w['polys'] || []) + (w['poly'] ? [w['poly']] : []) }.map { |pl| pg.call(pl) }.join
        if k == 'insul'          # 단열: 구간마다 번호, 밑에 번호별로 어디인지
          nums = its.each_with_index.map { |w, i| dot.call(w.merge('no' => i + 1), col, true) }.join
          under = %(<b style="font-size:3.3mm;color:#{dark};margin-right:4mm">단열 구간</b>) + its.each_with_index.map { |w, i| next '' if w['note'].to_s.empty?; %(<span style="display:inline-block;margin:0 4mm 1.5mm 0;font-size:3.1mm;white-space:nowrap"><i style="display:inline-block;width:4.4mm;height:4.4mm;border-radius:50%;background:#{col};color:#fff;font-style:normal;font-weight:bold;font-size:2.7mm;line-height:4.4mm;text-align:center;margin-right:1.2mm">#{i + 1}</i>#{e(w['note'].to_s.empty? ? '단열' : w['note'])}</span>) }.join
          under = '' if its.all? { |w| w['note'].to_s.empty? }
        else                     # 걸레받이 · 몰딩: 구간 표시 + 색상
          nums = ''
          fins = its.flat_map { |w| w['fins'] || [] }.map { |_lab, fin| fin }.compact
          under = %(<b style="font-size:3.3mm;color:#{dark};margin-right:4mm">#{nm} 색상</b>) + (fins.empty? ? '<span style="font-size:3.1mm">—</span>' : fins.map { |fin| %(<span style="display:inline-block;margin:0 5mm 1.5mm 0;font-size:3.1mm;white-space:nowrap">#{fin.is_a?(Array) ? "#{e(fin[0])} #{chip(fin[1])}" : e(fin)}</span>) }.join)
        end
        pages << <<-PAGE
<div class="page">#{head(d, "목공 · #{nm}", ino, total)}
<div class="body" style="display:block"><div class="lmap" style="width:215mm"><img src="#{e(d['plan'])}" style="opacity:.8"><svg class="cv2" viewBox="0 0 100 100" preserveAspectRatio="none">#{polys}</svg>#{nums}</div>
<div style="margin-top:3mm;text-align:center;max-height:26mm;overflow:hidden">#{under}</div></div>#{foot(d, ino, total)}</div>
        PAGE
        ino += 1
      end
      pages
    end

    def self.fold_zones(zones)
      by = {}
      zones.each { |z| by[z['name'].to_s] = z }
      out = []
      zones.each do |z|
        nm = z['name'].to_s
        next if nm =~ /\A(.+ \d+)-2\z/ && by[Regexp.last_match(1)]
        s = nm =~ / \d+\z/ ? by["#{nm}-2"] : nil
        if s
          z = z.merge('sub' => s,
                      'fins' => ((z['fins'] || []) + (s['fins'] || [])).uniq { |f| [f['surf'], f['name']] },
                      'reuse' => ((z['reuse'] || []) + (s['reuse'] || []).map { |r| [r[0], r[1], r[2], r[3], true] }).uniq { |r| r[0, 2] },
                      'fx' => ((z['fx'] || []) + (s['fx'] || [])).uniq { |x| x['name'] },
                      'note' => [z['note'].to_s.strip, s['note'].to_s.strip].reject(&:empty?).uniq.join("\n"))
        end
        out << z
      end
      out
    rescue StandardError => er
      DabinProposal.log("장면 합치기 오류: #{er.class}: #{er.message}")
      zones
    end

    # 스위치 쪽 · 콘센트 쪽: 평면도를 한 장 가득 키우고, 표시 바로 옆에 글을 붙인다 (스위치 = 구마다 켜는 조명, 콘센트 = 몇 구)
    def self.elec_page(d, title, its, el, no, total)
      sw = title == '스위치'
      col = sw ? '#1f66d1' : '#e8862b'
      pc = lambda { |v| (v.to_f * 100).round(2) }
      lines = its.select { |h| h['ln'] }.map { |h| a = h['ln']; %(<line x1="#{pc.call(a[0])}" y1="#{pc.call(a[1])}" x2="#{pc.call(a[2])}" y2="#{pc.call(a[3])}" stroke="#{col}" style="stroke-width:.3mm"/>) }.join
      marks = its.map do |h|
        m = %(<b style="position:absolute;left:#{pc.call(h['x'])}%;top:#{pc.call(h['y'])}%;width:4.6mm;height:4.6mm;margin:-2.3mm 0 0 -2.3mm;border-radius:50%;background:#{col};box-shadow:0 0 0 .3mm #fff"></b>)
        next m unless h['lx']
        body = %(<b>#{e(h['text'])}</b>)
        pos = h['side'] == 'l' ? "right:#{(100 - pc.call(h['lx'])).round(2)}%" : "left:#{pc.call(h['lx'])}%"
        m + %(<span style="position:absolute;#{pos};top:#{pc.call(h['ly'])}%;white-space:nowrap;background:#fff;border:.3mm solid #{col};border-radius:1.2mm;padding:.25mm 1.6mm;font-size:2.9mm;line-height:4.35mm;color:#{sw ? '#173f85' : '#7a4a12'}">#{body}</span>)
      end.join
      prod = ((el['prod'] || {})[sw ? 'sw' : 'oc'] || []).map { |t| e(t) }.join(' · ')
      leg = (sw ? '파란 원 = 스위치' : '주황 원 = 콘센트 · 한 자리에 여러 개면 한 줄에 같이 적음') + ' &nbsp;|&nbsp; ' + e((el['sum'] || {})[sw ? 'sw' : 'oc'].to_s) + (prod.empty? ? '' : ' &nbsp;|&nbsp; ' + prod)
      <<-PAGE
<div class="page">#{head(d, title, no, total)}
<div class="lmap" style="width:#{Read::ELEC_W.round}mm;margin:4mm auto 0;border:none"><img src="#{e(d['plan'])}" style="opacity:.45"><svg class="cv2" viewBox="0 0 100 100" preserveAspectRatio="none">#{lines}</svg>#{marks}</div>
<p style="position:absolute;left:11mm;right:11mm;bottom:12.5mm;margin:0;font-size:3mm;color:#4c5562;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">#{leg}</p>#{foot(d, no, total)}</div>
      PAGE
    end

    def self.build(d)
      zones = fold_zones(d['zones'] || [])
      furns = d['furn'] || []
      appls = d['appl'] || []
      rfs = d['reusef'] || []
      woods = d['wood'] || []
      wn = woods.empty? ? 0 : wood_count(woods)          # 목공 쪽 수 (작업마다 한 쪽 + 단열 한 쪽)
      el = d['elec'].is_a?(Hash) ? d['elec'] : {}
      esw = el['sw'] || []
      eoc = el['oc'] || []
      total = 4 + zones.size + furns.size + wn + (rfs.empty? ? 0 : 1) + (esw.empty? ? 0 : 1) + (eoc.empty? ? 0 : 1) + (appls.empty? ? 0 : 1)
      lt = d['lights'] || { 'items' => [], 'table' => [] }
      dots = lt['items'].reject { |it| it['x1'] }.map do |it|
        col = (LIGHT[it['kind']] || ['조명', '#e8532b'])[1]
        %(<i class="mk #{it['kind'] == 'multi' ? 'bar' : ''} #{%w[fan edge].include?(it['kind']) ? 'big' : ''}" style="left:#{(it['x'] * 100).round(2)}%;top:#{(it['y'] * 100).round(2)}%;background:#{col}"></i>)
      end.join
      lines = lt['items'].select { |it| it['x1'] }.map do |it|
        %(<line x1="#{(it['x1'] * 100).round(2)}" y1="#{(it['y1'] * 100).round(2)}" x2="#{(it['x2'] * 100).round(2)}" y2="#{(it['y2'] * 100).round(2)}" stroke="rgb(#{(it['rgb'] || [242, 169, 0]).join(',')})"/>)
      end.join
      nums = lt['items'].select { |it| it['x1'] }.map { |it| %(<i class="cn" style="left:#{((it['x1'] + it['x2']) * 50).round(2)}%;top:#{((it['y1'] + it['y2']) * 50).round(2)}%">#{it['no']}</i>) }.join
      marks = (lines.empty? ? '' : %(<svg class="cv2" viewBox="0 0 100 100" preserveAspectRatio="none">#{lines.gsub('stroke=', 'class="o" stroke="#7a5a00" data-s=')}#{lines}</svg>)) + dots + nums
      ltab = lt['table'].map do |k, n, c, cl, rgb, len, tmp, no|
        col = (LIGHT[k] || ['조명', '#e8532b'])
        qty = c.to_s
        %(<tr><td class="g" style="white-space:nowrap"><i class="dot#{k == 'cove' ? ' ln' : (k == 'multi' ? ' bar' : '')}" style="background:#{k == 'cove' && rgb ? "rgb(#{rgb.join(',')})" : col[1]}"></i>#{e(col[0])}</td><td>#{e(k == 'cove' ? "#{circ(no)} #{(len.to_f / 1000.0).round(1)}m" : short(n, k))}</td><td style="white-space:nowrap">#{tmp.to_s.empty? ? '—' : e(tmp)}</td><td class="n">#{qty}</td></tr>)
      end.join
      ltab = '<tr><td colspan="4" class="none">조명이 없습니다</td></tr>' if ltab.empty?
      nfx = (lt['shots'] || []).size
      per = nfx <= 8 ? 4 : nfx <= 10 ? 5 : 7
      fx = (lt['shots'] || []).map do |x|
        col = LIGHT[x['kind']] || ['조명', '#e8532b']
        %(<div class="fxc" style="width:#{((153.0 - (per - 1) * 2.5) / per - 0.05).round(2)}mm"><div class="fi" style="height:#{per == 4 ? 22 : per == 5 ? 19 : 16}mm"><img src="#{e(x['img'])}"></div><p><i class="dot" style="background:#{col[1]}"></i>#{e(x['name'])}</p></div>)
      end.join
      fx = %(<div class="fx" style="width:153mm;margin:1.2mm auto 0">#{fx}</div>) unless fx.empty?          # 배치도 바로 밑에 붙인다
      pages = []
      pages << <<-PAGE
<div class="page cover"><div class="cv"><p class="co">#{e(d['company'] || '다빈인테리어')}</p><h1>인테리어 제안서</h1>
<table class="ct"><tr><td>고객</td><td>#{e(d['client'])}</td></tr><tr><td>주소</td><td>#{e(d['addr'])}</td></tr><tr><td>공사기간</td><td>#{e(d['period'])}</td></tr><tr><td>작성일</td><td>#{e(d['date'])}</td></tr></table></div>#{d['logo'].to_s.empty? ? '' : %(<div class="lg"><img src="#{e(d['logo'])}"></div>)}#{foot(d, 1, total)}</div>
      PAGE
      pages << %(<div class="page">#{head(d, '평면도', 2, total)}<div class="full"><img src="#{e(d['plan'])}"></div>#{foot(d, 2, total)}</div>)
      pages << %(<div class="page">#{head(d, '아이소메트릭', 3, total)}<div class="full"><img src="#{e(d['iso'])}"></div>#{foot(d, 3, total)}</div>)
      pages << <<-PAGE
<div class="page">#{head(d, '전체 조명 배치도', 4, total)}
<div class="body"><div class="left"><div class="lmap"><img src="#{e(d['plan'])}">#{marks}</div>#{fx}</div>
<div class="right slim"><h2 class="lt">조명 수량</h2><table><tr><th class="lt" style="width:24mm">종류</th><th class="lt">크기</th><th class="lt" style="width:23mm">색온도</th><th class="lt r" style="width:10mm">수량</th></tr>#{ltab}</table></div></div>#{foot(d, 4, total)}</div>
      PAGE
      zones.each_with_index { |z, i| pages << zone(d, z, 5 + i, total) }
      furns.each_with_index { |f, i| pages << furn(d, f, 5 + zones.size + i, total) }
      pages.concat(wood_pages(d, woods, 5 + zones.size + furns.size, total)) unless woods.empty?
      unless rfs.empty?
        # 재사용 가구: 평면도 위에 그 가구 자리를 초록색으로 칠하고 번호를 붙인다 (어느 가구를 다시 쓰는지 한눈에)
        rno = 5 + zones.size + furns.size + wn
        polys = rfs.reject { |r| (r['poly'] || []).empty? }.map { |r| %(<polygon points="#{r['poly'].map { |x, y| "#{(x * 100).round(2)},#{(y * 100).round(2)}" }.join(' ')}" fill="#3fb97a" fill-opacity=".5" stroke="#2f7f55" stroke-width=".5mm" vector-effect="non-scaling-stroke"/>) }.join
        nums = rfs.flat_map { |r| (r['pts'].is_a?(Array) && !r['pts'].empty? ? r['pts'] : (r['x'] ? [[r['x'], r['y']]] : [])).map { |px, py| [r['no'], px, py] } }.map { |rn0, px, py| r = { 'no' => rn0, 'x' => px, 'y' => py, 'c' => (rfs.any? { |q| q['no'] == rn0 && q['skip'] } ? '#d9822b' : '#2f7f55') }; %(<i style="position:absolute;left:#{(r['x'] * 100).round(2)}%;top:#{(r['y'] * 100).round(2)}%;width:5.4mm;height:5.4mm;margin:-2.7mm 0 0 -2.7mm;border-radius:50%;background:#{r['c']};color:#fff;font-style:normal;font-weight:bold;font-size:3.2mm;line-height:5.4mm;text-align:center">#{r['no']}</i>) }.join
        rows = rfs.map { |r| %(<tr class="re"><td class="g">#{r['no'] || '—'}</td><td>#{e(r['name'])}</td><td style="white-space:nowrap">#{e(r['size'])}</td><td>#{r['skip'] ? '미시공' : '재사용'}</td></tr>) }.join
        pages << <<-PAGE
<div class="page">#{head(d, '재사용 항목', rno, total)}
<div class="body"><div class="left"><div class="lmap"><img src="#{e(d['plan'])}" style="opacity:.8"><svg class="cv2" viewBox="0 0 100 100" preserveAspectRatio="none">#{polys}</svg>#{nums}</div>
<p style="font-size:3mm;color:#6a7280;margin:2.5mm 0 0;text-align:center">초록색으로 표시한 곳이 기존 것을 그대로 다시 쓰는 자리입니다 · 주황색 번호는 시공하지 않는 구역입니다</p></div>
<div class="right slim"><h2 class="re" style="margin-top:0">재사용 항목</h2><table><tr><th class="re">번호</th><th class="re">항목</th><th class="re">내용</th><th class="re">비고</th></tr>#{rows}</table></div></div>#{foot(d, rno, total)}</div>
        PAGE
      end
      eno = 5 + zones.size + furns.size + wn + (rfs.empty? ? 0 : 1)
      pages << elec_page(d, '스위치', esw, el, eno, total) unless esw.empty?
      pages << elec_page(d, '콘센트', eoc, el, eno + (esw.empty? ? 0 : 1), total) unless eoc.empty?
      pages << appl(d, appls, total, total) unless appls.empty?
      # 미리보기에서 뺀 쪽은 넣지 않고, 쪽 번호를 다시 매긴다
      hide = begin
        JSON.parse(Sketchup.active_model.get_attribute(DICT, 'hide', '[]').to_s)
      rescue StandardError
        []
      end
      unless hide.empty?
        ttl = lambda { |pg| (m = pg.match(%r{<h1>인테리어 제안서<small>(.*?)</small>})) ? m[1] : '표지' }
        kept = pages.reject { |pg| hide.include?(ttl.call(pg)) || hide.map { |h| e(h) }.include?(ttl.call(pg)) }
        kept = pages if kept.empty?
        tot2 = kept.size
        pages = kept.each_with_index.map do |pg, i|
          pg.sub(%r{· \d+ / \d+ 쪽</div>}, "· #{i + 1} / #{tot2} 쪽</div>").sub(%r{<span class="pg">\d+ / \d+</span>}, %(<span class="pg">#{i + 1} / #{tot2}</span>))
        end
      end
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
.tg.re{background:#2f7f55}.tg.re.sk,.rn.sk{background:#d9822b !important}.tg.re.wk,.rn.wk{background:#1f66d1 !important}.rn{display:inline-block;width:4.2mm;height:4.2mm;border-radius:50%;background:#2f7f55;color:#fff;font-size:2.8mm;line-height:4.2mm;text-align:center;margin-right:1.2mm;font-weight:bold}
.subrow{display:flex;gap:3mm;margin-top:2mm;align-items:flex-start}.shot.sub{width:92mm;flex:none}.shot.sub img{height:51.75mm}.note.cmp{margin-top:2mm;padding:1.5mm 3mm;max-height:14mm;overflow:hidden}.note.cmp b{font-size:3.2mm;margin-right:2mm}.note.cmp p{display:inline;margin:0;font-size:3.2mm;line-height:1.5}.shot.sub .cap{font-size:3mm;padding:.7mm 2.4mm;left:2mm;top:2mm}.subrow .fx{margin-top:0;flex:1}
.cap{position:absolute;left:3mm;top:2.5mm;background:rgba(20,24,30,.78);color:#fff;font-size:3.6mm;padding:1mm 3.2mm;border-radius:4mm;font-weight:bold}
.tg{position:absolute;width:5.2mm;height:5.2mm;margin:-2.6mm 0 0 -2.6mm;border-radius:50%;background:#e8532b;color:#fff;font-style:normal;font-weight:bold;font-size:3.1mm;line-height:4.6mm;text-align:center;border:.3mm solid #fff;box-shadow:0 0 0 .2mm rgba(0,0,0,.4)}
.tags{display:flex;flex-wrap:wrap;gap:2.5mm;margin-top:3mm}.tgc{width:38.1mm}
.ti{position:relative;border:.3mm solid #c9ced6;border-radius:1.2mm;overflow:hidden}.ti img{display:block;width:100%;height:25mm;object-fit:cover}
.ti b{position:absolute;left:1mm;top:1mm;width:4.6mm;height:4.6mm;border-radius:50%;background:#e8532b;color:#fff;font-size:2.9mm;line-height:4.6mm;text-align:center}
.tgc p{margin:1mm 0 0;font-size:2.9mm;line-height:1.45;color:#3b4654;max-height:13mm;overflow:hidden}
.left{overflow:hidden;max-height:160mm}.left.ov{overflow:visible}.fx.fxb{flex:none;margin-top:0;position:relative;z-index:2}
.note{margin-top:3.5mm;border:.3mm solid #f0cfc4;background:#fff8f5;border-radius:2mm;padding:3mm 3.5mm}
.nr{display:flex;gap:3mm;align-items:flex-start}.nr .note{flex:1;min-width:0}.note b{font-size:3.6mm;color:#c2441f}.note.reb{border-color:#bfe3cd;background:#f3fbf6}.note.reb b{color:#2f7f55}.note p{margin:1.5mm 0 0;font-size:3.4mm;line-height:1.65;color:#3b4654}
.full{height:162mm;margin-top:4mm;display:flex;align-items:center;justify-content:center}.full img{max-width:100%;max-height:100%}
.lmap{position:relative;border:.3mm solid #c9ced6;border-radius:1.5mm;background:#fff}.lmap{width:153mm;margin:0 auto}.lmap img{display:block;width:100%;opacity:.55}.cn{position:absolute;width:4.6mm;height:4.6mm;margin:-2.3mm 0 0 -2.3mm;border-radius:50%;background:#fff;color:#7a5a00;border:.35mm solid #c98a00;font-style:normal;font-weight:bold;font-size:2.8mm;line-height:3.9mm;text-align:center}
.cv2{position:absolute;left:0;top:0;width:100%;height:100%}.cv2 line{stroke-width:1.1mm;stroke-linecap:round;vector-effect:non-scaling-stroke}.cv2 line.o{stroke-width:1.7mm}
.mk{position:absolute;width:2.6mm;height:2.6mm;border-radius:50%;margin:-1.3mm 0 0 -1.3mm;border:.3mm solid #fff;box-shadow:0 0 0 .2mm rgba(0,0,0,.45)}
.mk.big{width:5mm;height:5mm;margin:-2.5mm 0 0 -2.5mm}.mk.bar{width:6mm;height:2.4mm;border-radius:.7mm;margin:-1.2mm 0 0 -3mm}
.fa2{display:flex;gap:2mm}.fa2 .fa{flex:1;min-width:0}.fa{position:relative;border:.3mm solid #c9ced6;border-radius:1.5mm;background:#fff;overflow:hidden}.fa img{display:block;width:100%}
.fb{position:relative;overflow:hidden;margin:4mm auto 0;width:160mm;border:.3mm solid #c9ced6;border-radius:1.5mm;background:#fff}.fb img{display:block;width:100%}
.pm{position:relative;margin-top:1.5mm;border:.3mm solid #c9ced6;border-radius:1.5mm;overflow:hidden;background:#fff}.pm img{display:block;width:100%}.pm svg{position:absolute;left:0;top:0;width:100%;height:100%}.pm .pmk{fill:#e8532b;fill-opacity:.6;stroke:#b8320f;stroke-width:.5}.pm .pmr{position:absolute;width:11mm;height:11mm;margin:-5.5mm 0 0 -5.5mm;border:.7mm solid #e8532b;border-radius:50%;box-sizing:border-box}
.sv{position:absolute;left:0;top:0;width:100%;height:100%}.sv .hl{fill:#f08a24;fill-opacity:.45;stroke:#d9641a;stroke-width:.6}.sv .ar{stroke:#d9641a;stroke-width:1.3;stroke-linecap:round}.sv .ah{fill:#d9641a}
.lt2{position:absolute;width:5mm;height:5mm;margin:-2.5mm 0 0 -2.5mm;border-radius:1mm;background:#d9641a;color:#fff;font-style:normal;font-weight:bold;font-size:3.1mm;line-height:5mm;text-align:center}
h2.pmh{border-color:#e8532b;margin-top:3.5mm}h2.pmh small{font-weight:normal;font-size:2.7mm;color:#6a7380;margin-left:2mm}h2.sp2{border-color:#d9641a;margin-top:3.5mm}h2.sp2 small{font-weight:normal;font-size:2.7mm;color:#6a7380;margin-left:2mm}
.sps{display:flex;flex-wrap:wrap;gap:2.5mm}.spc{width:calc(50% - 1.25mm)}.spi{position:relative;height:33mm;border:.3mm solid #e7c3ad;border-radius:1.2mm;background:#fffaf6;display:flex;align-items:center;justify-content:center;overflow:hidden}.spi img{max-width:100%;max-height:100%}
.lb{position:absolute;left:1mm;top:1mm;width:5mm;height:5mm;border-radius:1mm;background:#d9641a;color:#fff;font-size:3.1mm;line-height:5mm;text-align:center}.spc p{margin:1mm 0 0;font-size:2.9mm;line-height:1.45;color:#3b4654}
.cap2{position:absolute;left:2mm;top:1.5mm;font-size:2.8mm;color:#6a7380;z-index:2}.nb{display:inline-block;width:4.4mm;height:4.4mm;border-radius:50%;background:#e8532b;color:#fff;font-size:2.8mm;line-height:4.4mm;text-align:center;margin-right:1.5mm}
.fx{display:flex;flex-wrap:wrap;gap:2.5mm;margin-top:3mm}.fxc{width:20.7mm}.fi{border:.3mm solid #c9ced6;border-radius:1.2mm;background:#fff;height:16mm;display:flex;align-items:center;justify-content:center}.fi img{max-width:100%;max-height:100%}
.fxc p{margin:1mm 0 0;font-size:2.8mm;line-height:1.35;max-height:10.5mm;overflow:hidden;color:#22262c;font-weight:bold}.fxc p span{display:block;font-weight:normal;color:#6a7380;font-size:2.4mm}
.dot{display:inline-block;width:2.6mm;height:2.6mm;border-radius:50%;margin-right:1.5mm;vertical-align:middle}.dot.ln{width:5mm;height:1mm;border-radius:.5mm;box-shadow:0 0 0 .15mm #7a5a00}.dot.bar{width:5mm;height:2.2mm;border-radius:.6mm}
h2{font-size:4.1mm;margin:0 0 1.8mm;padding-left:2.2mm;border-left:1.3mm solid #22262c}
h2.lt{border-color:#e0a21a;margin-top:3.5mm}h2.et{border-color:#5d6877;margin-top:3.5mm}h2.re{border-color:#2f9e63;margin-top:3.5mm}
.right.slim h2.lt{margin-top:0}
table{width:100%;border-collapse:collapse;font-size:3.3mm}
th{background:#22262c;color:#fff;font-weight:normal;padding:1.3mm 2mm;text-align:left;font-size:3.1mm}
th.lt{background:#8a6a12}th.et{background:#5d6877}th.re{background:#2f7f55}th.r{text-align:right}
td{padding:1.3mm 2mm;border-bottom:.2mm solid #e3e6eb;vertical-align:middle}
td.g{font-weight:bold;color:#4c5562;background:#fff;white-space:nowrap}td.n{text-align:right;width:14mm;white-space:nowrap}
td.none{color:#8b94a1;text-align:center}
tr.re td{background:#f1faf4}tr.re td.g{background:#e3f4ea;color:#2f7f55}
.un{color:#b0541f;font-size:3mm}
.right.slim table{font-size:2.9mm}.right.slim .chip{width:5mm;height:3mm}
.chip{display:inline-block;width:8mm;height:4mm;border-radius:.8mm;border:.2mm solid #b9bfc8;vertical-align:middle}
.foot{position:absolute;left:11mm;right:11mm;bottom:5mm;display:flex;font-size:3mm;color:#6a7380;border-top:.2mm solid #d5d9df;padding-top:1.8mm}.foot .warn{margin:0 auto;color:#b0441f;font-weight:bold}.foot .pg{font-weight:bold;color:#22262c;font-size:3.4mm}
.cover .lg{position:absolute;right:16mm;top:28mm;width:105mm;height:130mm;display:flex;align-items:center;justify-content:center}.cover .lg img{max-width:100%;max-height:100%}
.cover .cv{height:170mm;display:flex;flex-direction:column;justify-content:center;padding-left:14mm}
.cover .co{font-size:5mm;color:#4c5562;margin:0 0 3mm;letter-spacing:.5mm}.cover h1{font-size:19mm;margin:0 0 14mm;letter-spacing:-.8mm}
.ct{width:150mm;font-size:4.6mm}.ct td{padding:2.6mm 3mm;border-bottom:.2mm solid #cfd4db}.ct td:first-child{width:32mm;color:#4c5562;font-weight:bold}
@media print{body{background:#fff}.bar{display:none}.page{margin:0;box-shadow:none}}
</style></head><body>
<div class="bar"><b>인테리어 제안서</b> · #{pages.size}쪽 <button onclick="window.print()">인쇄 · PDF로 저장</button><span style="opacity:.75">PDF로 저장할 때: 용지 A4 · 방향 가로 · 여백 없음 · "배경 그래픽" 켜기</span></div>
#{pages.join("\n")}
<script>
// 잘림 방지: 왼쪽·오른쪽 칸의 내용이 칸 높이를 넘으면 그 칸을 통째로 줄여서 다 보이게 한다 (그림이 다 읽힌 뒤 한 번 더)
function dabinFit(){var cs=document.querySelectorAll('.page .left,.page .right');for(var i=0;i<cs.length;i++){var c=cs[i];if(c.className.indexOf('ov')>=0)continue;
  c.style.transform='';var bd=c.parentNode,top=c.getBoundingClientRect().top,h=bd.getBoundingClientRect().bottom-top,need=0;
  for(var j=0;j<c.children.length;j++){var r=c.children[j].getBoundingClientRect();if(r.height>0&&r.bottom-top>need)need=r.bottom-top;}
  if(need>h+2){c.style.overflow='visible';c.style.maxHeight='none';c.style.transformOrigin='0 0';c.style.transform='scale('+(h/need).toFixed(4)+')';}}}
dabinFit();window.addEventListener('load',dabinFit);
</script>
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
  # 모델이 바뀌었는지 지켜본다 → 제안서 창으로 돌아오면 저절로 새로 고친다
  class DirtyObs < Sketchup::ModelObserver
    def onTransactionCommit(_m); Panel.mark_dirty; end
    def onTransactionUndo(_m); Panel.mark_dirty; end
    def onTransactionRedo(_m); Panel.mark_dirty; end
  end

  module Panel
    def self.mark_dirty
      @dirty = true unless @building || @making || (@quiet_until && Time.now < @quiet_until)
    end

    # 제안서 루비가 스스로 적어 넣는 것(설명 · 뺀 쪽 등)은 "모델이 바뀐 것"으로 치지 않는다
    def self.quiet
      @quiet_until = Time.now + 1.5
    end

    # 점검용 기록: 장면이 새로 생기면 그때 제안서 루비가 무엇을 하고 있었는지 적어 둔다 (기록만 한다)
    class PageLog < Sketchup::PagesObserver
      def onElementAdded(pages, page)
        DabinProposal.log("장면 생김: '#{page.name}' (모두 #{pages.size}) | 제안서 #{Panel.doing}")
      rescue StandardError
        nil
      end
    end

    def self.doing
      @making ? '만드는 중' : (@building ? '미리보기 읽는 중' : '쉬는 중')
    end

    def self.watch_pages(model)
      @page_log ||= PageLog.new
      model.pages.remove_observer(@page_log)
      model.pages.add_observer(@page_log)
    rescue StandardError
      nil
    end
    def self.show
      model = Sketchup.active_model
      watch_pages(model)
      @dlg.close if @dlg && @dlg.visible?
      @dlg = UI::HtmlDialog.new(dialog_title: '제안서', preferences_key: 'DabinProposal3', width: 1180, height: 780, resizable: false, style: UI::HtmlDialog::STYLE_DIALOG)
      dlg = @dlg
      (dlg.set_on_closed { DabinProposal.log("제안서 창 닫힘 (#{Panel.doing})") }) rescue nil          # (점검용 기록) 창이 언제 닫혔는지
      dlg.add_action_callback('make') do |_ctx, json|
        DabinProposal.log('제안서 만들기 누름')          # (점검용 기록)
        v = begin
          JSON.parse(json.to_s)
        rescue StandardError
          {}
        end
        %w[client addr period].each { |k| model.set_attribute(DICT, k, v[k].to_s) }
        model.set_attribute(DICT, 'codes', v['codes'].to_json) if v['codes'].is_a?(Hash)
        Sketchup.write_default(DICT, 'company', v['company'].to_s.strip[0, 40]) if v.key?('company')
        notes = {}
        (v['zones'] || []).each { |z| notes[z['name'].to_s] = z['note'].to_s }
        model.set_attribute(DICT, 'notes', notes.to_json)
        model.set_attribute(DICT, 'off', (v['off'] || []).to_json)
        model.set_attribute(DICT, 'fnotes', v['fnotes'].to_json) if v['fnotes'].is_a?(Hash)
        # 버튼을 누른 그 자리에서 바로 하지 않고, 한 박자 뒤에 단계별로 시작한다 (스케치업이 꺼지는 것을 막는다)
        UI.start_timer(0.2, false) do
          begin
            DabinProposal.log('제안서 만들기: 준비 시작')          # (점검용 기록)
            Make.zone_cancel; @building = false          # 미리보기 사진을 찍던 중이면 그만두고 만든다
            # 천장 묶음 안에 들어가 고치는 중이면 스케치업이 천장 태그를 끄지 못하게 해서 평면도를 못 찍는다 → 묶음 편집을 닫고 만든다
            ceil_open = lambda { (model.active_path || []).any? { |x| x.layer && x.layer.name.to_s.include?('천장') } }
            ((model.active_path = nil) rescue nil) if ceil_open.call
            if ceil_open.call
              UI.messagebox("천장 묶음을 고치는 중입니다.\n묶음 밖을 클릭해 편집을 닫은 뒤 다시 눌러 주세요.")
              dlg.execute_script('done(null)') if dlg.visible?
              next
            end
            @making = true
            Make.start(model, v, v['zones'] || []) do |dir, err|
              @making = false; @dirty = false; Panel.quiet
              if dir
                model.set_attribute(DICT, 'made', { 'dir' => dir, 'zones' => (v['zones'] || []).map { |z| z['name'].to_s }, 'lights' => Make.light_shots, 'furn' => Make.furn_shots, 'zd' => Make.zone_made, 'zdv' => 4 }.to_json)   # 미리보기에 지난번 캡처를 보여 주려고 적어 둔다
                file = File.join(dir, '제안서.html')
                safe = v['client'].to_s.gsub(%r{[\\/:*?"<>|]}, ' ').strip
                pdf = File.join(dir, "제안서#{safe.empty? ? '' : "_#{safe}"}.pdf")
                made = Pdf.make(file, pdf)
                # 전에 만든 PDF 가 열려 있어 못 덮어쓴 경우 → 시간을 붙인 새 이름으로 한 번 더
                made ||= Pdf.make(file, pdf.sub(/\.pdf\z/, "_#{Time.now.strftime('%H%M%S')}.pdf")) if Pdf.browser
                UI.openURL('file:///' + (made || file).tr('\\', '/').gsub(' ', '%20'))
                Make.tidy_dir(dir, (v['zones'] || []).map { |z| z['name'].to_s }) if made          # PDF 가 만들어졌으면 장면 컷과 PDF 만 남긴다 (PDF 를 못 만들었으면 브라우저 인쇄에 필요하니 그대로 둔다)
                DabinProposal.log("PDF: #{made || '못 만듦 (브라우저 인쇄로 대신)'}")
                dlg.execute_script("done(#{dir.tr('/', '\\').to_json}, #{made ? 'true' : 'false'}, #{Make.tag_count[0]}, #{Make.tag_count[1]})") if dlg.visible?
              else
                UI.messagebox("제안서를 만들지 못했습니다.\n#{err}")
                dlg.execute_script('done(null)') if dlg.visible?
              end
            end
          rescue StandardError => e
            @making = false
            DabinProposal.log("오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
            UI.messagebox("제안서를 만들지 못했습니다.\n#{e.class}: #{e.message}")
            dlg.execute_script('done(null)') if dlg.visible?
          end
        end
      end
      # 새로고침: 적어 둔 것(고객 정보·구역 메모·품번)을 먼저 저장하고, 지금 모델을 다시 읽어 창 내용을 새로 그린다 (창은 닫지 않는다)
      dlg.add_action_callback('refresh') do |_ctx, json|
        v = (JSON.parse(json.to_s) rescue {})
        if v.is_a?(Hash)
          %w[client addr period].each { |k| model.set_attribute(DICT, k, v[k].to_s) if v.key?(k) }
          model.set_attribute(DICT, 'codes', v['codes'].to_json) if v['codes'].is_a?(Hash)
          Sketchup.write_default(DICT, 'company', v['company'].to_s.strip[0, 40]) if v.key?('company')
          if v['zones'].is_a?(Array)
            notes = {}
            v['zones'].each { |z| notes[z['name'].to_s] = z['note'].to_s }
            model.set_attribute(DICT, 'notes', notes.to_json)
          end
          model.set_attribute(DICT, 'off', v['off'].to_json) if v['off'].is_a?(Array)
          model.set_attribute(DICT, 'fnotes', v['fnotes'].to_json) if v['fnotes'].is_a?(Hash)
        end
        UI.start_timer(0.05, false) do
          begin
            Tags.ensure_shots(model)
            @zone_force = false          # 소스 사진은 찍어 둔 것을 쓴다 (새 소스만 찍는다 · 제안서를 만들 때는 종류마다 새로 찍는다)
            @dirty = true                # 새로고침을 누르면 장면 사진은 언제나 지금 모델로 다시 찍는다
            render(dlg, model) if dlg.visible? && !@building
          rescue StandardError => e
            DabinProposal.log("새로고침 오류: #{e.class}: #{e.message}")
          end
        end
      end
      # 고객 정보는 적는 대로 모델에 넣어 둔다 (제안서 만들기·새로고침을 누르지 않아도, 스케치업을 저장하면 파일에 남는다)
      dlg.add_action_callback('info') do |_ctx, json|
        v = (JSON.parse(json.to_s) rescue {})
        if v.is_a?(Hash)
          ch = %w[client addr period].select { |k| v.key?(k) && model.get_attribute(DICT, k, '').to_s != v[k].to_s }
          unless ch.empty?
            Panel.quiet
            ch.each { |k| model.set_attribute(DICT, k, v[k].to_s) }
          end
          Sketchup.write_default(DICT, 'company', v['company'].to_s.strip[0, 40]) if v.key?('company')
        end
      end
      dlg.add_action_callback('tag') { |_ctx| Sketchup.focus if Sketchup.respond_to?(:focus); model.select_tool(DabinProposal::TagTool.new) }
      dlg.add_action_callback('logo') do |_ctx|
        begin
          src = UI.openpanel('로고 파일 고르기', '', 'Image Files|*.png;*.jpg;*.jpeg;*.gif;*.bmp||')
          if src && File.exist?(src)
            ext = File.extname(src).downcase
            dst = File.join(File.dirname(__FILE__), '_info', "logo#{ext}")
            FileUtils.mkdir_p(File.dirname(dst))
            FileUtils.cp(src, dst)
            Sketchup.write_default(DICT, 'logo', dst)
            dlg.execute_script("setLogo(#{DabinProposal.file_url(dst).to_json})")
          end
        rescue StandardError => er
          DabinProposal.log("로고 고르기 오류: #{er.class}: #{er.message}")
          UI.messagebox("로고 파일을 넣지 못했습니다.\n#{er.message}")
        end
      end
      dlg.add_action_callback('logodel') do |_ctx|
        Sketchup.write_default(DICT, 'logo', '')
        dlg.execute_script('setLogo(null)')
      end
      dlg.add_action_callback('codes') do |_ctx, json|
        h = (JSON.parse(json.to_s) rescue nil)
        model.set_attribute(DICT, 'codes', h.to_json) if h.is_a?(Hash)
      end
      dlg.add_action_callback('zone') do |_ctx, i|
        pg = model.pages.to_a[i.to_i]
        model.pages.selected_page = pg if pg
      end
      dlg.add_action_callback('tagz') do |_ctx, i|
        pg = model.pages.to_a[i.to_i]
        next unless pg
        model.pages.selected_page = pg
        Sketchup.focus if Sketchup.respond_to?(:focus)
        model.select_tool(DabinProposal::TagTool.new(pg.name.to_s))
      end
      dlg.add_action_callback('tagf') do |_ctx, pid|
        Sketchup.focus if Sketchup.respond_to?(:focus)
        model.select_tool(DabinProposal::TagTool.new(nil, pid.to_i))
      end
      dlg.add_action_callback('tagdel') do |_ctx, i|
        list = Tags.list(model)
        gone = (i.to_i >= 0 && i.to_i < list.size) ? list.delete_at(i.to_i) : nil
        (File.delete(Tags.shot_path(gone)) if gone && gone['id'] && File.exist?(Tags.shot_path(gone))) rescue nil
        Tags.save(model, list)
        model.active_view.invalidate
      end
      @obs ||= {}
      unless @obs[model]
        @obs[model] = DirtyObs.new
        model.add_observer(@obs[model])
      end
      # 제안서 창으로 돌아왔을 때: 그 사이 모델이 바뀌었으면 저절로 새로 고친다 (장면 사진 · 마감재 · 소스)
      # 모델이 바뀌어도 저절로 다시 읽지 않는다 (바꿀 때마다 멈추지 않게). 바뀌었다고만 알려 주고, 새로고침을 눌렀을 때 다시 읽는다
      dlg.add_action_callback('chk') do |_ctx|
        if @dirty && !@building && !@making && dlg.visible?
          dlg.execute_script("var m=document.getElementById('msg');if(m)m.textContent='모델이 바뀌었습니다. 새로고침을 누르면 반영됩니다.'")
        end
      end
      dlg.add_action_callback('pvreal') do |_ctx, json|
        r = Panel.real_preview(model, (JSON.parse(json.to_s) rescue nil))
        dlg.execute_script("setReal(#{r[0].to_json}, #{r[1].to_json})") if r && dlg.visible?
      end
      dlg.add_action_callback('fxoff') { |_ctx, json| Panel.quiet; model.set_attribute(DICT, 'fxoff', ((JSON.parse(json.to_s) rescue {}).to_json)) }
      dlg.add_action_callback('hide') { |_ctx, json| Panel.quiet; model.set_attribute(DICT, 'hide', (JSON.parse(json.to_s) rescue []).to_json) }
      dlg.add_action_callback('openfolder') { |_ctx, client| DabinProposal.open_folder(client) }          # 창 아래 '폴더 열기': 제안서가 저장되는 폴더
      dlg.add_action_callback('folder') { |_ctx, dir| UI.openURL('file:///' + dir.to_s.tr('\\', '/').gsub(' ', '%20')) }
      Tags.ensure_shots(model)
      dlg.set_html(WAIT_HTML)                 # 창부터 띄우고, 사진은 장면 하나씩 찍은 뒤 내용을 채운다 (찍는 동안 스케치업이 멈춘 것처럼 보이지 않게)
      dlg.set_size(1180, 780)                 # 창 크기 고정 (미리보기 A4 와 글씨 크기가 늘 같게)
      dlg.center
      dlg.show
      render(dlg, model)
    end

    WAIT_HTML = '<!DOCTYPE html><html><head><meta charset="utf-8"><style>html,body{height:100%;margin:0}body{display:flex;align-items:center;justify-content:center;font:15px "Malgun Gothic",sans-serif;color:#555;background:#f4f4f2}</style></head><body><div id="msg">제안서를 준비하는 중입니다…</div></body></html>'.freeze

    # 장면 사진을 하나씩 찍어 둔 다음 창 내용을 그린다
    def self.render(dlg, model)
      force = @zone_force ? true : false
      fresh = (@dirty == false)
      @building = true
      tick = lambda do |i, n|
        next false unless dlg.visible?
        t = n > 0 ? "장면 사진을 찍는 중입니다… (#{[i + 1, n].min}/#{n})" : '모델을 읽는 중입니다…'
        Sketchup.status_text = "제안서: #{t}"
        (dlg.execute_script("var m=document.getElementById('msg');if(m)m.textContent=#{t.to_json}")) rescue nil
        true
      end
      t0 = Time.now
      Make.zone_run(model, force, fresh, tick) do
        begin
          DabinProposal.log("장면 사진 준비 #{(Time.now - t0).round(1)}초 (장면 #{model.pages.size} · #{force ? '새로고침' : (fresh ? '그대로' : '바뀜')})")
          @zone_force = false
          dlg.set_html(html(model)) if dlg.visible?
          Sketchup.status_text = ''
        rescue StandardError => e
          DabinProposal.log("창 그리기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
        ensure
          @building = false
        end
      end
    end

    # 설명을 달거나 지우면 열려 있는 창의 목록도 바꾼다
    def self.tags_changed
      return unless @dlg && @dlg.visible?
      @dlg.execute_script("setTags(#{Tags.for_preview(Sketchup.active_model).to_json})")
    rescue StandardError
      nil
    end

    # 미리보기에 넣을 "만든 제안서 그대로": 지난번에 만든 자료(data.json)를 실제 제안서와 똑같은 틀로 다시 짠다.
    #   v = 지금 설정창에 적혀 있는 값(고객 · 주소 · 설명 · 켠 장면) → 그것만 바꿔 넣는다. → [HTML, [쪽 이름…]] / 만든 적이 없으면 nil
    def self.real_preview(model, v = nil)
      return nil          # 미리보기는 언제나 지금 모델 그대로 보여 준다 ('제안서 만들기'를 누르지 않아도 가구 쪽·재사용 쪽까지 바로 반영되게). 만들어 둔 제안서 화면은 쓰지 않는다
      made = (JSON.parse(model.get_attribute(DICT, 'made', '{}').to_s) rescue {})
      dir = made['dir'].to_s
      f = File.join(dir, 'data.json')
      return nil unless made['zdv'].to_i == 4 && !dir.empty? && File.exist?(f)
      d = JSON.parse(File.read(f, encoding: 'UTF-8'))
      if v.is_a?(Hash)
        %w[client addr period].each { |k| d[k] = v[k].to_s if v.key?(k) }
        d['company'] = v['company'].to_s.strip unless v['company'].to_s.strip.empty?
        if v['zones'].is_a?(Array)
          notes = {}
          v['zones'].each { |z| notes[z['name'].to_s] = z['note'].to_s }
          d['zones'] = (d['zones'] || []).select { |z| notes.key?(z['name'].to_s) }
          d['zones'].each { |z| z['note'] = notes[z['name'].to_s] }
        end
        (d['furn'] || []).each { |x| x['note'] = v['fnotes'][x['pid'].to_s].to_s if v['fnotes'].key?(x['pid'].to_s) } if v['fnotes'].is_a?(Hash)
      end
      fu = lambda { |p| 'file:///' + p.to_s.tr('\\', '/').gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23') + "?#{(File.mtime(p).to_i rescue 0)}" }
      (d['zones'] || []).each do |z|
        n = z['name'].to_s
        z['img'] = fu.call(Make.zone_img[n]) if Make.zone_img[n]
        z['fins'] = Make.zone_fins[n] if Make.zone_fins.key?(n)
        z['fx'] = Make.zone_fx[n].reject { |on, _| on.to_s =~ Read::CEIL_EQUIP || (Read.fx_off(model)[n] || []).include?(on.to_s) }.map { |on, f2| { 'name' => on.to_s, 'img' => fu.call(f2) } } if Make.zone_fx.key?(n)
        z['lights'] = []; z['prods'] = []          # (재사용은 지우지 않는다: 장면 쪽 오른쪽 목록 아래 '재사용 목록'에 나온다)
        z['reuse'] = Make.zone_reuse[n] if Make.zone_reuse.key?(n)
        z['reuse'] ||= []
      end
      html = Html.build(d)
      titles = html.scan(/<div class="page.*?(?=<div class="page|<\/body>)/m).map do |pg|
        m = pg.match(%r{<h1>인테리어 제안서<small>(.*?)</small>})
        m ? m[1].gsub('&lt;', '<').gsub('&gt;', '>').gsub('&quot;', '"').gsub('&amp;', '&') : '표지'
      end
      base = 'file:///' + dir.tr('\\', '/').gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23') + '/'
      stamp = File.mtime(f).to_i
      html = html.gsub(/src="([^"]+)"/) do |m|
        u = m[5..-2].to_s
        u.start_with?('file:', 'data:', 'http:', 'https:') ? m : %(src="#{base}#{u.gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23')}?#{stamp}")
      end
      html = html.sub('</style>', '.bar{display:none}html,body{background:transparent;overflow:hidden}.page{margin:0 0 6mm 0;box-shadow:none}</style>')
      [html, titles]
    rescue StandardError => e
      DabinProposal.log("미리보기(만든 제안서) 오류: #{e.class}: #{e.message}")
      nil
    end

    def self.html(model)
      @building = true
      @pt = [[nil, Time.now]]          # 점검용: 창을 그릴 때 어느 부분이 얼마나 걸렸는지 기록에 남긴다 (기록만 한다)
      r = html_build(model)
      lap('나머지')
      tot = @pt.last[1] - @pt.first[1]
      DabinProposal.log("창 그리기 #{tot.round(1)}초 — " + @pt.each_cons(2).map { |a, b| "#{b[0]} #{(b[1] - a[1]).round(1)}" }.join(' · ')) if tot >= 1.0
      r
    ensure
      @building = false
      @dirty = false
      quiet
    end

    def self.lap(name)
      @pt << [name, Time.now] if @pt
    end

    def self.html_build(model)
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
      # 지난번에 만든 캡처가 남아 있으면 미리보기에 그 그림을 넣는다 (없으면 자리만 보여 준다)
      made = begin
        JSON.parse(model.get_attribute(DICT, 'made', '{}').to_s)
      rescue StandardError
        {}
      end
      url = lambda do |f|
        next nil if f.to_s.empty?
        pth = File.join(made['dir'].to_s, f)
        made['dir'].to_s.empty? || !File.exist?(pth) ? nil : 'file:///' + pth.tr('\\', '/').gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23')
      end
      shots = { plan: url.call('plan.png'), iso: url.call('iso.png'), zones: {} }
      fresh = (@dirty == false)          # 지난번에 창을 그린 뒤로 모델이 안 바뀌었다
      begin          # (점검용 기록) 지금 스타일의 선 설정 — 읽기만 한다
        ro = model.rendering_options
        fc = ro['ForegroundColor']
        DabinProposal.log("스타일 선 설정: EdgeColorMode=#{ro['EdgeColorMode'].inspect} 선색=#{fc.respond_to?(:to_a) ? fc.to_a.inspect : fc.inspect} 윤곽선=#{ro['DrawSilhouettes'].inspect}/#{ro['SilhouetteWidth'].inspect} 안개=#{ro['DisplayFog'].inspect} 선보임=#{ro['EdgeDisplayMode'].inspect} 스타일=#{model.styles.selected_style ? model.styles.selected_style.name : '-'}#{model.styles.respond_to?(:active_style_changed) && model.styles.active_style_changed ? ' (바뀐 채 저장 안 됨)' : ''}")
      rescue StandardError => e
        DabinProposal.log("스타일 기록 오류: #{e.class}: #{e.message}")
      end
      qv = Make.quick_views(model, fresh)          # 평면도·아이소는 지금 모델 그대로 새로 찍어 보여 준다
      lap('평면도')
      fq = lambda { |f| f && File.exist?(f) ? 'file:///' + f.tr('\\', '/').gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23') + "?#{Time.now.to_i}" : nil }
      shots[:plan] = fq.call(qv[0]) || shots[:plan]
      shots[:iso] = fq.call(qv[1]) || shots[:iso]
      (made['zones'] || []).each_with_index { |n, i| shots[:zones][n.to_s] = url.call(format('zone_%02d.png', i + 1)) }
      zd_pv = {}          # 지난번에 만든 제안서의 장면별 표·소스 확대 사진 → 미리보기에도 만든 것과 같게 보여 준다
      (made['zdv'].to_i == 4 ? (made['zd'] || {}) : {}).each do |n, z|
        next unless z.is_a?(Hash)
        zd_pv[n] = z.merge('fx' => (z['fx'] || []).reject { |x| x['name'].to_s =~ Read::CEIL_EQUIP }.map { |x| { 'name' => x['name'].to_s, 'img' => url.call(x['img']) } })
      end
      zq = Make.zone_quick(model, @zone_force ? true : false, fresh)          # 장면마다 지금 모델 그대로의 미리보기 사진 (새 장면도 바로 보이게)
      @zone_force = false
      zq.each { |n, f| shots[:zones][n] = fq.call(f) || shots[:zones][n] }
      lap('장면')
      Make.zone_fins.each { |n, fl| zd_pv[n] = (zd_pv[n] || { 'fx' => [] }).merge('fins' => fl) }
      Make.zone_reuse.each { |n, rl| zd_pv[n] = (zd_pv[n] || { 'fx' => [] }).merge('reuse' => rl) }
      zfx = {}
      Make.zone_fx.each { |n, l| zfx[n] = l.reject { |on, _| on.to_s =~ Read::CEIL_EQUIP }.map { |on, f| { 'name' => on.to_s, 'img' => fq.call(f) } } }
      lmarks = []
      lights_pv = begin
        lt = Read.lights(model)
        ls = Read.light_shots(model, lt)
        fu = lambda { |f| f && File.exist?(f) ? 'file:///' + f.tr('\\', '/').gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23') : nil }
        lmarks = qv[2] ? Read.light_marks(lt, qv[2]).map { |it| it.merge('col' => (Html::LIGHT[it['kind']] || ['조명', '#e8532b'])[1]) } : []
        Read.light_table(lt).map { |k, n, c, cl, rgb, len, tmp, no| { 'temp' => tmp.to_s, 'kind' => (Html::LIGHT[k] || ['조명'])[0], 'cove' => (k == 'cove'), 'col' => (k == 'cove' && rgb ? "rgb(#{rgb.join(',')})" : (Html::LIGHT[k] || ['조명', '#e8532b'])[1]), 'name' => n, 'short' => (k == 'cove' ? "#{Html.circ(no)} #{(len.to_f / 1000.0).round(1)}m" : Html.short(n, k)), 'n' => c.to_s, 'color' => cl.to_s, 'rgb' => rgb, 'img' => fu.call(ls["#{k}|#{n}"]) } }
      rescue StandardError => e
        DabinProposal.log("조명 미리보기 오류: #{e.class}: #{e.message}")
        []
      end
      lap('조명')
      codes = begin
        c = JSON.parse(model.get_attribute(DICT, 'codes', '{}').to_s)
        c.is_a?(Hash) ? c : {}
      rescue StandardError
        {}
      end
      furn_all = Read.furniture(model)
      lap('가구 읽기')
      reuse_pv = qv[2] ? Read.reuse_marks(furn_all.select { |f| f[:reuse] }, qv[2], model) : []
      lap('재사용 자리')
      furn_list = furn_all.reject { |f| f[:reuse] || Read.film_furn?(f) }          # 재사용 가구는 한 쪽으로 모은다 (가구마다 한 쪽씩 만들지 않는다)
      fq2 = Make.furn_quick(model, furn_list)
      lap('가구 사진')
      ffq = Make.furn_fx_quick(model, furn_list)
      lap('가구 소스')
      furl = lambda { |f| f && File.exist?(f) ? 'file:///' + f.tr('\\', '/').gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23') : nil }
      fnotes = (JSON.parse(model.get_attribute(DICT, 'fnotes', '{}').to_s) rescue {})
      furn_pv = furn_list.map do |f|
        q = fq2[f[:pid]] || []
        meta = q[2].is_a?(Hash) ? q[2] : {}
        { 'pid' => f[:pid], 'note' => fnotes[f[:pid].to_s].to_s, 'kind' => f[:kind], 'name' => f[:name], 'door' => f[:door], 'top' => f[:top], 'glass' => f[:glass], 'niche' => f[:niche], 'wood' => f[:wood], 'wood2' => f[:wood2], 'finx' => f[:finx], 'pmark' => (qv[2] ? Read.plan_mark(f, qv[2]) : nil),
          'items' => f[:items].each_with_index.map { |(t, n, _, k), i| { 'no' => i + 1, 'type' => t, 'name' => n, 'key' => "#{f[:pid]}|#{k}", 'xy' => (meta['items'] || [])[i] } },
          'specials' => f[:specials].each_with_index.map { |sp, i| m2 = (meta['specials'] || [])[i]; [('A'.ord + i).chr, sp[:desc], m2, furl.call(m2 && m2['img'])] },
          'iso' => furl.call(q[0]), 'iso2' => ((q[2] || {})['iso2'] ? furl.call(q[2]['iso2']) : nil), 'iso2cap' => (q[2] || {})['iso2cap'], 'topimg' => furl.call(q[1]), 'rearz' => (meta['rearz'] || []), 'fxs' => (ffq[f[:pid]] || []).map { |nm, ff| { 'name' => nm, 'img' => furl.call(ff) } } }
      end
      appl_pv = []          # (가전 쪽은 뺐다)
      wood_pv = begin
        wl = Read.woodwork(model)
        wq = wl.empty? ? {} : Make.wood_quick(model, wl)
        Read.wood_marks(wl, qv[2]).map { |w| w.merge('img' => furl.call(wq[w['pid']])) }
      rescue StandardError => e
        DabinProposal.log("목공 미리보기 준비 오류: #{e.class}: #{e.message}")
        []
      end
      elec_pv = qv[2] ? Read.elec_marks(Read.elec(model), qv[2]) : nil
      lap('스위치·콘센트')
      init = { elec: elec_pv, logo: DabinProposal.file_url(DabinProposal.logo), company: DabinProposal.company, furn: furn_pv, wood: wood_pv, reusef: reuse_pv, appl: appl_pv, codes: codes, client: model.get_attribute(DICT, 'client', '').to_s, addr: model.get_attribute(DICT, 'addr', '').to_s,
               period: model.get_attribute(DICT, 'period', '').to_s, zones: zones, lights: lights_pv, marks: lmarks, tags: Tags.for_preview(model), shots: shots, fxoff: Read.fx_off(model), hasReal: (Panel.real_preview(model) ? true : false), hide: (JSON.parse(model.get_attribute(DICT, 'hide', '[]').to_s) rescue []), zd: zd_pv, zfx: zfx, date: Time.now.strftime('%Y-%m-%d') }
      <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}body{margin:0;font-family:'Malgun Gothic',sans-serif;font-size:13px;background:#eef1f5;color:#1f2733}
.head{padding:12px 16px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.box{margin:10px 12px;padding:12px;background:#fff;border:1px solid #dde2ea;border-radius:10px}
.box h4{margin:0 0 8px;font-size:13px;color:#1857c2}
.f{display:flex;align-items:center;gap:8px;margin-bottom:8px}.f:last-child{margin-bottom:0}.f label{width:66px;font-weight:bold;color:#5d6877}
input[type=text],textarea{flex:1;font-family:inherit;font-size:13px;padding:6px 8px;border:1px solid #c3cad6;border-radius:6px}
textarea{width:100%;height:44px;resize:vertical;margin-top:5px}
.z{border:1px solid #c9d2df;border-radius:10px;padding:10px 10px 8px;margin-bottom:12px;background:#f7f9fc}.z:last-child{margin-bottom:0}.z b{font-size:14px}.z textarea{background:#fff}
.z .zt{margin:6px 0 0 4px;padding-left:10px;border-left:3px solid #f0b9a6}.z .zt:empty{display:none}.z .zt .tgl{border-top:0;padding:4px 0}
.tip{color:#6a7482;font-size:12px;line-height:1.65}
.foot{position:sticky;bottom:0;background:#eef1f5;padding:10px 12px;display:flex;gap:8px;justify-content:flex-end;align-items:center}
button{font-family:inherit;font-size:14px;padding:9px 20px;border-radius:9px;border:1px solid #1f66d1;background:#1f66d1;color:#fff;font-weight:bold;cursor:pointer}
button:disabled{background:#9fb3cf;border-color:#9fb3cf;cursor:default}
button.sub{font-size:13px;padding:6px 14px;background:#fff;color:#1f66d1;margin-top:8px}.fr{display:flex;align-items:center;gap:8px;padding:4px 0}.fr b.nb{flex:none;width:20px;height:20px;border-radius:50%;background:#e8532b;color:#fff;font-size:11px;line-height:20px;text-align:center}.fr span{flex:1;min-width:0;line-height:1.4}.fr input{flex:none;width:150px!important}
.zn{cursor:pointer}.zn:hover{color:#1857c2;text-decoration:underline}.za{float:right;color:#1f66d1;cursor:pointer;font-size:12px}.tgl{display:flex;align-items:flex-start;gap:8px;padding:5px 0;border-top:1px solid #eef1f5}.tgl b{flex:none;width:20px;height:20px;border-radius:50%;background:#e8532b;color:#fff;font-size:11px;line-height:20px;text-align:center}.tgl span{flex:1;line-height:1.5}.tgl a{color:#b0441f;cursor:pointer;font-size:12px;flex:none}
#msg{margin-right:auto;font-size:12px;color:#2f7f55}
.fxl{margin:6px 0 0 4px;font-size:12px;color:#3b4654;line-height:1.9}.fxl:empty{display:none}.fxl span{display:block;color:#6a7482;font-size:11px}.fxl label{display:block;cursor:pointer}
html,body{height:100%}.wrap{display:flex;height:100%}.colL{width:520px;flex:none;display:flex;flex-direction:column;height:100%;border-right:1px solid #dde2ea}
.scr{flex:1;overflow:auto}.colR{flex:1;min-width:0;display:flex;flex-direction:column;height:100%;background:#d9dde3}
.ph{padding:12px 16px;background:#22262c;color:#fff;font-size:14px;font-weight:bold}.ph span{font-weight:normal;opacity:.75;font-size:12px;margin-left:8px}
#pv{flex:1;overflow:auto;padding:12px 14px}
.px{position:absolute;right:6px;top:4px;z-index:6;font-size:10px;color:#fff;background:#b3402a;border-radius:4px;padding:2px 7px;cursor:pointer;opacity:.25}.pg:hover .px{opacity:1}
.hb{width:600px;margin:0 auto 10px;font-size:12px;color:#3b4654;line-height:2}.hb a{display:inline-block;background:#fff;border:1px solid #c3cad6;border-radius:5px;padding:0 8px;margin-left:4px;color:#1f66d1;cursor:pointer}
.pg{position:relative;background:#fff;width:600px;flex:none;aspect-ratio:297/210;margin:0 auto 12px;box-shadow:0 2px 8px rgba(0,0,0,.2);padding:3% 3.7% 2.4%;overflow:hidden;font-size:10px;color:#22262c}
.pt{display:flex;align-items:flex-end;border-bottom:2px solid #22262c;padding-bottom:1%}.pt b{font-size:17px;letter-spacing:-.5px}.pt small{font-size:11px;color:#4c5562;margin-left:8px}
.pt .mt{margin-left:auto;text-align:right;font-size:9px;color:#4c5562;line-height:1.6}
.pb{position:absolute;left:3.7%;right:3.7%;top:15%;bottom:8%;display:flex;gap:2%}
.pf{position:absolute;left:3.7%;right:3.7%;bottom:2.2%;display:flex;font-size:8px;color:#6a7380;border-top:1px solid #d5d9df;padding-top:.6%}.pf i{font-style:normal;margin:0 auto;color:#b0441f;font-weight:bold}.pf b{color:#22262c}
.im{position:relative;border:1px solid #c9ced6;border-radius:4px;overflow:hidden;background:#fff;display:flex;align-items:center;justify-content:center;color:#7d8794;text-align:center;line-height:1.7;font-size:11px}
.im img{position:absolute;left:0;top:0;width:100%;height:100%}.im.fit img{object-fit:contain}.im.cov img{object-fit:cover}.im.dim img{object-fit:contain;opacity:.55}
.im.z{flex:none!important;aspect-ratio:16/9}.im.dim.z{aspect-ratio:1.7;width:95.6%;align-self:center}.pl{overflow:hidden}.pl .tr{margin-top:-1%}
.tm{position:absolute;z-index:3;width:16px;height:16px;margin:-8px 0 0 -8px;border-radius:50%;background:#e8532b;color:#fff;font-style:normal;font-weight:bold;font-size:9px;line-height:14px;text-align:center;border:1px solid #fff}
.tr{display:flex;flex-wrap:wrap;gap:1.6%}.tc{width:23.8%}.tb2{position:relative;aspect-ratio:38/25;border:1px solid #c9ced6;border-radius:3px;background:#fff;color:#9aa3af;font-size:8px;display:flex;align-items:center;justify-content:center}
.tc.n5{width:15.3%}.tc.n5 p{font-size:6.5px;line-height:1.3;max-height:26px}.tc.lc{width:12.8%}.tc.lc p{font-size:6.5px;line-height:1.3;max-height:26px}.tb2{overflow:hidden}.tb2 img{position:absolute;left:0;top:0;width:100%;height:100%;object-fit:cover}.tb2 b{z-index:2;position:absolute;left:3px;top:3px;width:13px;height:13px;border-radius:50%;background:#e8532b;color:#fff;font-size:8px;line-height:13px;text-align:center}.tc p{margin:2px 0 0;font-size:8px;line-height:1.4;color:#3b4654;max-height:34px;overflow:hidden}
.cv2{position:absolute;left:0;top:0;width:100%;height:100%;z-index:2}.cv2 line{stroke-width:3px;stroke-linecap:round;vector-effect:non-scaling-stroke}.cv2 line.o{stroke-width:5px}
.md{position:absolute;z-index:3;width:7px;height:7px;margin:-3.5px 0 0 -3.5px;border-radius:50%;border:1px solid #fff;box-shadow:0 0 0 .5px rgba(0,0,0,.45)}.md.big{width:12px;height:12px;margin:-6px 0 0 -6px}
.lg{display:inline-block;width:7px;height:7px;border-radius:50%;margin-right:4px;vertical-align:middle;box-shadow:0 0 0 .5px rgba(0,0,0,.45)}.lg.ln{width:13px;height:3px;border-radius:1.5px}
.cn{position:absolute;z-index:4;width:14px;height:14px;margin:-7px 0 0 -7px;border-radius:50%;background:#fff;color:#7a5a00;border:1px solid #c98a00;font-style:normal;font-weight:bold;font-size:8px;line-height:12px;text-align:center}
.cp{position:absolute;left:8px;top:7px;background:rgba(20,24,30,.78);color:#fff;font-size:10px;padding:2px 9px;border-radius:10px;font-weight:bold;z-index:2}
.pl{width:56%;display:flex;flex-direction:column;gap:3%}.pl.w{width:66%}.pr{flex:1;min-width:0;overflow:hidden}
.nt{border:1px solid #f0cfc4;background:#fff8f5;border-radius:5px;padding:5px 8px;font-size:9px;line-height:1.55;color:#3b4654;max-height:34%;overflow:hidden}.nt b{color:#c2441f;display:block;font-size:10px}.nt.c{padding:3px 8px;flex:none}.nt.c b{display:inline;margin-right:5px}
.h2{font-size:11px;font-weight:bold;padding-left:6px;border-left:4px solid #22262c;margin:0 0 4px}.h2.lt{border-color:#e0a21a}.h2.re{border-color:#2f9e63}
.tb{font-size:8.5px;margin-bottom:8px}.tb div{display:flex;border-bottom:1px solid #e3e6eb}.tb div span{flex:1;padding:2.5px 6px}
.tb .th{background:#22262c;color:#fff;border:0}.tb .th.lt{background:#8a6a12}.tb .th.re{background:#2f7f55}.tb .au{color:#8b94a1;justify-content:center;padding:3px}
.cv{position:absolute;left:8%;top:22%}.cv p{margin:0 0 6px;font-size:13px;color:#4c5562;letter-spacing:1px}.cv h1{margin:0 0 26px;font-size:44px;letter-spacing:-2px}
.cv .ct div{display:flex;border-bottom:1px solid #cfd4db;font-size:12px;width:330px}.cv .ct span{padding:6px 8px}.cv .ct span:first-child{width:76px;color:#4c5562;font-weight:bold}
</style></head><body><div class="wrap"><div class="colL">
<div class="head">제안서</div><div class="scr">
<div class="box"><h4>업체 · 고객 정보</h4>
  <div class="f"><label>업체명</label><input type="text" id="company" placeholder="다빈인테리어"></div>
  <div class="f"><label>로고</label><button class="sub" style="margin:0" onclick="sketchup.logo()">로고 파일 고르기</button><button class="sub" style="margin:0;color:#b0441f;border-color:#e2b9a8" onclick="sketchup.logodel()">지우기</button><span id="lgn" class="tip"></span></div>
  <div class="f"><label>고객 이름</label><input type="text" id="client"></div>
  <div class="f"><label>주소</label><input type="text" id="addr"></div>
  <div class="f"><label>공사기간</label><input type="text" id="period" placeholder="예: 2027-01-05 ~ 2027-02-10"></div>
</div>
<div class="box"><h4>자동으로 들어가는 쪽</h4><div class="tip">표지 → 평면도(천장 숨김) → 아이소메트릭(천장 숨김 · 배경 투명) → 전체 조명 배치도 → 아래 구역들<br>모델을 고친 뒤에는 이 버튼을 다시 누르면 지금 모델 그대로 새로 만들어집니다 (고객 정보와 설명은 기억합니다). PDF 로도 저장됩니다.</div></div>
<div class="box"><h4>구역 (저장해 둔 장면 순서대로 한 쪽씩 · 욕실은 맨 뒤)</h4><div id="zones"></div></div>
<div class="box" id="fbox"><h4>가구 · 가전 (가구마다 한 쪽씩 맨 뒤 · 가구 루비로 만든 것과 이름에 \"가구\"가 들어간 것 · 이름에 \"재사용\"이 들어간 가구는 한 쪽에 모음 · 품번을 적으면 표에 나옵니다)</h4><div id="furn"></div></div>
<div class="box"><h4>포인트 설명 (그곳이 보이는 장면 쪽에, 사진 아래 작은 확대 사진과 함께 들어갑니다)</h4>
  <div class="tip">위 구역에서 <b>＋ 이 장면에 설명 달기</b> 를 누르면 그 장면으로 바뀌고, 클릭해서 단 설명이 그 장면 밑에 붙습니다. 아래 버튼으로 달면 그곳이 보이는 첫 장면에 자동으로 붙습니다.</div>
  <div id="tags"></div><button class="sub" onclick="sketchup.tag()">＋ 설명 달기 (모델에서 클릭)</button></div>
</div><div class="foot"><span id="msg"></span><button class="sub" style="margin:0 8px 0 0;white-space:nowrap" onclick="openFolder()">폴더 열기</button><button class="sub" style="margin:0 8px 0 0;white-space:nowrap" onclick="refresh()">새로고침</button><button id="go" onclick="go()">제안서 만들기</button></div>
</div><div class="colR"><div class="ph">미리보기<span id="pn"></span></div><div id="pv"></div></div></div>
<script>
var S=#{init.to_json};
function el(i){return document.getElementById(i);}
// 미리보기 잘림 방지: 왼쪽·오른쪽 칸의 내용이 칸 높이를 넘으면 그 칸을 통째로 줄여서 다 보이게 한다 (다 만든 제안서의 dabinFit 과 같은 방식)
var pvFitT=null;
function pvFit(){var cs=document.querySelectorAll('#pv .pg .pl,#pv .pg .pr');for(var i=0;i<cs.length;i++){var c=cs[i];
  if(c.getAttribute('data-fit')===null)c.setAttribute('data-fit',c.style.overflow=='visible'?'x':'');
  if(c.getAttribute('data-fit')=='x')continue;
  c.style.transform='';c.style.overflow='';var top=c.getBoundingClientRect().top,h=c.parentNode.getBoundingClientRect().bottom-top,need=0;
  for(var j=0;j<c.children.length;j++){var r=c.children[j].getBoundingClientRect();if(r.height>0&&r.bottom-top>need)need=r.bottom-top;}
  if(need>h+2){c.style.overflow='visible';c.style.transformOrigin='0 0';c.style.transform='scale('+(h/need).toFixed(4)+')';}}}
document.addEventListener('load',function(ev){if(ev.target&&ev.target.tagName=='IMG'){clearTimeout(pvFitT);pvFitT=setTimeout(pvFit,120);}},true);
function esc(s){return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/"/g,'&quot;');}
el('company').value=S.company;el('client').value=S.client;el('addr').value=S.addr;el('period').value=S.period;
var h='';
if(!S.zones.length)h='<div class="tip">저장해 둔 장면이 없습니다. 지금은 표지·평면도·아이소메트릭·조명 배치도만 만들어집니다.<br>구역 쪽을 넣으려면 보여 줄 화면을 장면(Scene)으로 저장해 주세요. 장면 이름이 그 쪽의 제목이 됩니다 (예: 현관, 거실 1, 거실 2).</div>';
S.zones.forEach(function(z,i){h+='<div class="z"><label><input type="checkbox" id="on'+i+'"'+(z.on?' checked':'')+'></label> <b class="zn" title="클릭하면 스케치업이 이 장면으로 바뀝니다" onclick="sketchup.zone('+i+')">'+esc(z.name)+'</b><a class="za" onclick="sketchup.tagz('+i+')">＋ 이 장면에 설명 달기</a><textarea id="nt'+i+'" placeholder="고객 요청 · 설명 (적으면 그 쪽에 들어갑니다. 비워 둬도 됩니다)">'+esc(z.note)+'</textarea><div class="fxl" id="fxl'+i+'"></div><div class="zt" id="zt'+i+'"></div></div>';});
el('zones').innerHTML=h;
function assign(zs){var tz={},free=[];zs.forEach(function(z){tz[z.name]=[];});
  (S.tags||[]).forEach(function(t,gi){if(t.furn)return;var put=false;for(var k=0;k<zs.length;k++){var hit=null;t.at.forEach(function(q){if(q.z===zs[k].name)hit=q;});if(hit&&tz[zs[k].name].length<8){tz[zs[k].name].push({text:t.text,img:t.img,x:hit.x,y:hit.y,gi:gi});put=true;}}if(!put)free.push({text:t.text,gi:gi});});
  return {tz:tz,free:free};}
var CODES=S.codes||{},ctimer=null;
function codeIn(key,v){CODES[key]=v;pv();clearTimeout(ctimer);ctimer=setTimeout(function(){sketchup.codes(JSON.stringify(CODES));},500);}
(function(){var h='';
  (S.furn||[]).forEach(function(f,fi){h+='<div class="z"><label><input type="checkbox" id="fon'+fi+'"'+((S.hide||[]).indexOf('가구 · '+f.name)<0?' checked':'')+' onchange="fOn('+fi+')"></label> <b>'+esc(f.name)+'</b><a class="za" onclick="sketchup.tagf('+f.pid+')">＋ 이 가구에 설명 달기</a><textarea id="fnt'+fi+'" placeholder="고객 요청 · 설명 (적으면 그 쪽에 들어갑니다. 비워 둬도 됩니다)" oninput="fNote('+fi+')">'+esc(f.note||'')+'</textarea>';
    if(!f.items.length)h+='<div class="tip">들어간 것(싱크볼·수전·식기세척기 등)이 없습니다.</div>';
    f.items.forEach(function(t,ti){h+='<div class="fr"><b class="nb">'+t.no+'</b><span>'+esc(t.type)+(t.name?' · '+esc(t.name):'')+'</span><input type="text" placeholder="품번" data-k="'+esc(t.key)+'" value="'+esc(CODES[t.key]||'')+'"></div>';});
    h+='<div class="zt" id="ft'+f.pid+'"></div></div>';});
  if((S.appl||[]).length){h+='<div class="z"><b>가전</b>';S.appl.forEach(function(a){h+='<div class="fr"><span>'+esc(a.name)+' · '+a.n+'대</span><input type="text" placeholder="품번" data-k="'+esc(a.key)+'" value="'+esc(CODES[a.key]||'')+'"></div>';});h+='</div>';}
  el('furn').innerHTML=h||'<div class="tip">가구 루비로 만든 가구나 다빈 가전이 없습니다.</div>';
  Array.prototype.forEach.call(el('furn').querySelectorAll('input[type=text]'),function(i){i.addEventListener('input',function(){codeIn(i.getAttribute('data-k'),i.value);});});
})();
function setLogo(u){S.logo=u;el('lgn').textContent=u?'표지 오른쪽에 들어갑니다':'로고 없음';if(window.pvReady)pv();}
function isBath(n){return /욕실|화장실|bath/i.test(n);}
function onZones(){var a=[],b=[];S.zones.forEach(function(z,i){if(el('on'+i).checked)(isBath(z.name)?b:a).push({name:z.name,note:el('nt'+i).value});});return a.concat(b);}
function tline(t,k){return '<div class="tgl"><b>'+k+'</b><span>'+esc(t.text)+'</span><a onclick="sketchup.tagdel('+t.gi+')">지우기</a></div>';}
function setTags(a){S.tags=a;var as=assign(onZones());
  S.zones.forEach(function(z,i){var l=as.tz[z.name]||[],t='',n=0;l.forEach(function(x){t+=tline(x,++n);});el('zt'+i).innerHTML=t;});
  (S.furn||[]).forEach(function(fu){var box=el('ft'+fu.pid);if(!box)return;var t='';(S.tags||[]).forEach(function(x,gi){if(x.furn===fu.pid)t+=tline({text:x.text,gi:gi},'✎');});box.innerHTML=t;});
  var f='';as.free.forEach(function(x){f+=tline(x,'·');});
  el('tags').innerHTML=f?('<div class="tip" style="margin-top:6px">아래 설명은 붙을 장면이 없어 제안서에 안 들어갑니다 (보이는 장면이 없거나 그 장면의 체크가 꺼짐).</div>'+f):'';
  if(window.pvReady)pv();}
// 미리보기: 제안서가 어떤 쪽들로, 어떤 모양으로 나오는지 미리 보여 준다 (그림은 지난번에 만든 캡처가 있으면 그것, 없으면 자리만)
function ffx(f){var l=[];(f.fxs||[]).forEach(function(x){if(x.img)l.push({name:x.name,img:x.img});});(f.items||[]).forEach(function(t){var nm=t.name||t.type;if(l.some(function(q){return q.name==nm;}))return;var g=null;Object.keys(S.zfx||{}).forEach(function(z){(S.zfx[z]||[]).forEach(function(x){if(!g&&x.name==nm&&x.img)g=x.img;});});if(g)l.push({name:nm,img:g});});
  return l.length?'<div class="tr" style="margin-top:6px">'+l.slice(0,8).map(function(x){return '<div class="tc"><div class="tb2"><img style="object-fit:contain" src="'+esc(x.img)+'" onerror="this.remove()"></div><p>'+esc(x.name)+'</p></div>';}).join('')+'</div>':'';}
function im(cls,src,cap,txt){return '<div class="im '+cls+'" style="flex:1">'+(cap?'<span class="cp">'+esc(cap)+'</span>':'')+(src?'<img src="'+esc(src)+'" onerror="this.remove()">':'<span>'+txt+'</span>')+'</div>';}
function tb(c,cols,msg){return '<div class="tb"><div class="th '+c+'">'+cols.map(function(t){return '<span>'+t+'</span>';}).join('')+'</div><div class="au">'+msg+'</div></div>';}
function fxList(){S.zones.forEach(function(z,i){var b=el('fxl'+i);if(!b)return;var l=(S.zfx||{})[z.name]||[],off=(S.fxoff||{})[z.name]||[];
  b.innerHTML=l.length?'<span>아래에 넣을 소스</span>'+l.map(function(x,k){return '<label><input type="checkbox"'+(off.indexOf(x.name)<0?' checked':'')+' onchange="fxTog('+i+','+k+',this.checked)"> '+esc(x.name)+'</label>';}).join(''):'';});}
function fxTog(i,k,on){var z=S.zones[i],x=((S.zfx||{})[z.name]||[])[k];if(!x)return;S.fxoff=S.fxoff||{};var a=(S.fxoff[z.name]||[]).filter(function(n){return n!=x.name;});if(!on)a.push(x.name);S.fxoff[z.name]=a;sketchup.fxoff(JSON.stringify(S.fxoff));pv();}
var PT=[],REAL=null,RT=[],rq=null,noReq=false;
function fieldsNow(){var zs=onZones();return {company:el('company').value,client:el('client').value,addr:el('addr').value,period:el('period').value,zones:zs,fnotes:fNotes()};}
function reqReal(){if(!S.hasReal)return;clearTimeout(rq);rq=setTimeout(function(){sketchup.pvreal(JSON.stringify(fieldsNow()));},450);}
function setReal(h,t){REAL=h;RT=t||[];noReq=true;pv();noReq=false;}
function hidePgT(i){S.hide=(S.hide||[]).concat([RT[i]]);sketchup.hide(JSON.stringify(S.hide));pv();}
function showH(i){var t=S.hide[i];S.hide=S.hide.filter(function(x){return x!=t;});sketchup.hide(JSON.stringify(S.hide));pv();}
function drawReal(){var n=RT.length,sc=600/1122.52,ph=816.38*sc,hd=S.hide||[];
  var hb=hd.length?'<div class="hb">뺀 쪽: '+hd.map(function(t,i){return '<a onclick="showH('+i+')">'+esc(t)+' ↩</a>';}).join(' ')+'</div>':'';
  var btn=RT.map(function(t,i){return '<a class="px" style="top:'+(i*ph+4)+'px;opacity:.8" onclick="hidePgT('+i+')">✕ 이 쪽 빼기</a>';}).join('');
  var y=el('pv').scrollTop;
  el('pv').innerHTML=hb+'<div style="position:relative;width:600px;height:'+Math.ceil(n*ph)+'px;margin:0 auto;overflow:hidden"><iframe id="rf" scrolling="no" style="border:0;width:1122.52px;height:'+Math.ceil(n*816.38+8)+'px;transform:scale('+sc+');transform-origin:0 0;display:block;background:transparent"></iframe>'+btn+'</div>';
  el('rf').srcdoc=REAL;el('pv').scrollTop=y;
  (S.furn||[]).forEach(function(f,fi){var c=el('fon'+fi);if(c)c.checked=hd.indexOf('가구 · '+f.name)<0;});
  el('pn').textContent='모두 '+n+'쪽 · A4 가로 · 마지막으로 만든 제안서 그대로 (모델을 고친 뒤에는 다시 만들어야 바뀝니다)';}
function fOn(fi){var t='가구 · '+S.furn[fi].name,on=el('fon'+fi).checked;S.hide=(S.hide||[]).filter(function(x){return x!=t;});if(!on)S.hide.push(t);sketchup.hide(JSON.stringify(S.hide));pv();}
function fNote(fi){S.furn[fi].note=el('fnt'+fi).value;pv();}
function fNotes(){var o={};(S.furn||[]).forEach(function(f,fi){var t=el('fnt'+fi);o[f.pid]=t?t.value:(f.note||'');});return o;}
function hidePg(k){S.hide=(S.hide||[]).concat([PT[k]]);sketchup.hide(JSON.stringify(S.hide));pv();}
function showPg(k){S.hide=(S.hide||[]).filter(function(t){return t!=PT[k];});sketchup.hide(JSON.stringify(S.hide));pv();}
function pv(){
  if(S.hasReal){if(noReq){drawReal();return;}reqReal();if(REAL!==null)return;}
  var co=el('company').value.replace(/^ +| +$/g,'')||'다빈인테리어',c=el('client').value,a=el('addr').value,p=el('period').value,zs=onZones();
  var total=4+zs.length+(S.furn||[]).length+(S.wood||[]).filter(function(w){return w.img&&['insul','base','mould'].indexOf(w.kind)<0;}).length+['insul','base','mould'].filter(function(k){return (S.wood||[]).some(function(w){return w.kind==k;});}).length+((S.reusef||[]).length?1:0)+(((S.elec||{}).sw||[]).length?1:0)+(((S.elec||{}).oc||[]).length?1:0)+((S.appl||[]).length?1:0),out=[],no=0;
  function top(t){no++;return '<div class="pt"><b>인테리어 제안서</b><small>'+esc(t)+'</small><div class="mt">'+esc(c)+(a?' · '+esc(a):'')+'<br>공사기간: '+(p?esc(p):'—')+' · '+no+' / '+total+' 쪽</div></div>';}
  function ft(){return '<div class="pf"><span>'+esc(co)+' · 작성일 '+S.date+'</span><i>※ 본 제안서의 내용은 현장 상황에 따라 변경될 수 있습니다.</i><b>'+no+' / '+total+'</b></div>';}
  no=1;
  out.push('<div class="pg"><div class="cv"><p>'+esc(co)+'</p><h1>인테리어 제안서</h1><div class="ct"><div><span>고객</span><span>'+esc(c)+'</span></div><div><span>주소</span><span>'+esc(a)+'</span></div><div><span>공사기간</span><span>'+esc(p)+'</span></div><div><span>작성일</span><span>'+S.date+'</span></div></div></div>'+(S.logo?'<img style="position:absolute;right:6%;top:14%;width:34%;height:62%;object-fit:contain" src="'+esc(S.logo)+'" onerror="this.remove()">':'')+ft()+'</div>');
  no=1;
  out.push('<div class="pg">'+top('평면도')+'<div class="pb">'+im('fit',S.shots.plan,'','평면도<br>천장을 숨기고 위에서 본 모습이 들어갑니다')+'</div>'+ft()+'</div>');
  out.push('<div class="pg">'+top('아이소메트릭')+'<div class="pb">'+im('fit',S.shots.iso,'','아이소메트릭<br>천장을 숨기고 비스듬히 내려다본 모습이 들어갑니다')+'</div>'+ft()+'</div>');
  var lrow='',ltb='',nf=(S.lights||[]).filter(function(l){return !l.cove;}).length,per=nf<=8?4:nf<=10?5:7;
  (S.lights||[]).forEach(function(l){if(!l.cove)lrow+='<div class="tc" style="width:'+((100-(per-1)*1.6)/per)+'%"><div class="tb2" style="aspect-ratio:38/'+(per==4?25:per==5?26:29)+'">확대 사진'+(l.img?'<img style="object-fit:contain;background:#fff" src="'+esc(l.img)+'" onerror="this.remove()">':'')+'</div><p><b>'+esc(l.name)+'</b></p></div>';
    ltb+='<div><span style="white-space:nowrap;flex:1.25"><i class="lg'+(l.cove?' ln':'')+'" style="background:'+(l.col||'#e8532b')+'"></i>'+esc(l.kind)+'</span><span style="flex:2.1">'+esc(l.short)+'</span><span style="white-space:nowrap;flex:1.25">'+(esc(l.temp)||'—')+'</span><span style="text-align:right;flex:.5">'+esc(l.n)+'</span></div>';});
  var ln='',dt='';(S.marks||[]).forEach(function(m){
    if(m.x1!==undefined){var c='rgb('+(m.rgb||[242,169,0]).join(',')+')';ln+='<line class="o" x1="'+m.x1*100+'" y1="'+m.y1*100+'" x2="'+m.x2*100+'" y2="'+m.y2*100+'" stroke="#7a5a00"/><line x1="'+m.x1*100+'" y1="'+m.y1*100+'" x2="'+m.x2*100+'" y2="'+m.y2*100+'" stroke="'+c+'"/>';dt+='<i class="cn" style="left:'+(m.x1+m.x2)*50+'%;top:'+(m.y1+m.y2)*50+'%">'+m.no+'</i>';}
    else dt+='<i class="md'+(m.kind=='fan'||m.kind=='edge'?' big':'')+'" style="left:'+m.x*100+'%;top:'+m.y*100+'%;background:'+m.col+'"></i>';});
  var mk4=(ln?'<svg class="cv2" viewBox="0 0 100 100" preserveAspectRatio="none">'+ln+'</svg>':'')+dt;
  out.push('<div class="pg">'+top('전체 조명 배치도')+'<div class="pb"><div class="pl">'+im('dim z',S.shots.plan,'','조명 배치도<br>평면도 위에 조명 자리가 색 점으로 찍힙니다').replace(/<.div>$/,mk4+'</div>')+(lrow?'<div class="tr" style="margin-top:-2.3%">'+lrow+'</div>':'<div class="nt" style="border-color:#e6d9b0;background:#fffbee"><b style="color:#8a6a12">등기구 확대 사진</b>소스넣기 루비로 넣은 조명이 있으면, 종류마다 그 등기구만 따로 찍은 사진이 여기에 나옵니다</div>')+'</div><div class="pr"><div class="h2 lt">조명 수량</div>'+(ltb?'<div class="tb"><div class="th lt"><span style="flex:1.25">종류</span><span style="flex:2.1">크기</span><span style="flex:1.25">색온도</span><span style="text-align:right;flex:.5">수량</span></div>'+ltb+'</div>':tb('lt',['종류','제품명','수량'],'소스넣기 루비로 넣은 조명이 없습니다'))+'</div></div>'+ft()+'</div>');
  var tz=assign(zs).tz;
  var zn={};zs.forEach(function(z){zn[z.name]=z;});
  zs.forEach(function(z){
    var bm=z.name.match(/^(.+ [0-9]+)-2$/);if(bm&&zn[bm[1]])return;          // 이어 찍은 반대편 장면은 따로 쪽을 만들지 않는다 (앞 장면 쪽의 왼쪽 아래에 들어간다)
    var sb=/ [0-9]+$/.test(z.name)?zn[z.name+'-2']:null,stg=sb?tz[sb.name]:[],smk='';
    var all=tz[z.name],ru=[],tg=all,mk='',row='';
    tg.forEach(function(t,k){if(t.x!==null&&t.x!==undefined)mk+='<i class="tm" style="left:'+(t.x*100)+'%;top:'+(t.y*100)+'%">'+(k+1)+'</i>';});
    stg.forEach(function(t,k){if(t.x!==null&&t.x!==undefined)smk+='<i class="tm" style="left:'+(t.x*100)+'%;top:'+(t.y*100)+'%">'+(tg.length+k+1)+'</i>';});
    if(row)row='<div class="tr">'+row+'</div>';
    var ntx=z.note.replace(/^ +| +$/g,'');if(sb&&sb.note.replace(/^ +| +$/g,''))ntx=(ntx?ntx+String.fromCharCode(10):'')+sb.note.replace(/^ +| +$/g,'');
    var nt=ntx?'<div class="nt"><b>고객 요청 · 설명</b>'+esc(ntx).split(String.fromCharCode(10)).join('<br>')+'</div>':'';
    var zd=(S.zd||{})[z.name],fxr='',szd=sb?(S.zd||{})[sb.name]:null;
    if(sb&&(zd||szd)){var z0=zd||{},z1=szd||{},mf=(z0.fins||[]).slice(),mr=(z0.reuse||[]).slice();
      (z1.fins||[]).forEach(function(f){if(!mf.some(function(q){return q.surf==f.surf&&q.name==f.name;}))mf.push(f);});
      (z1.reuse||[]).forEach(function(r){if(!mr.some(function(q){return q[0]==r[0]&&q[1]==r[1];}))mr.push([r[0],r[1],r[2],r[3],1]);});
      zd={fins:mf,reuse:mr,fx:(z0.fx||[]).concat(z1.fx||[])};}
    function rws(c,cols,rs,msg,fx){function sp(t,k){return '<span'+(fx?' style="flex:'+fx[k]+'"':'')+'>'+t+'</span>';}return rs&&rs.length?'<div class="tb"><div class="th '+c+'">'+cols.map(sp).join('')+'</div>'+rs.map(function(r){return '<div>'+r.map(sp).join('')+'</div>';}).join('')+'</div>':(msg?tb(c,cols,msg):'');}
    var fxs=((S.zfx||{})[z.name]||(zd&&zd.fx)||[]).filter(function(x){return (((S.fxoff||{})[z.name])||[]).indexOf(x.name)<0;});
    if(sb)((S.zfx||{})[sb.name]||[]).forEach(function(x){if((((S.fxoff||{})[sb.name])||[]).indexOf(x.name)<0&&!fxs.some(function(q){return q.name==x.name;}))fxs.push(x);});
    if(fxs.length){fxr='<div class="tr">'+fxs.map(function(x){return '<div class="tc"><div class="tb2">'+(x.img?'<img style="object-fit:contain" src="'+esc(x.img)+'" onerror="this.remove()">':'소스 사진')+'</div><p>'+esc(x.name)+'</p></div>';}).join('')+'</div>';}
    var rr=ru.map(function(t){return ['',esc(t.text.split('재사용').join(' ').replace(/^ +| +$/g,'')||t.text),'재사용'];});
    if(zd)(zd.reuse||[]).forEach(function(r){var k=esc(r[0]||''),n=esc(r[1]||'');if(rr.some(function(q){return q[1]==n;}))return;var no=rr.length+1,sk=String(r[1]||'').indexOf('미시공')==0,wk=String(r[1]||'').indexOf('시공 부위')==0,rc=sk?'#d9822b':(wk?'#1f66d1':'#2f7f55');
      if(r[2]!==null&&r[2]!==undefined){var dot='<i class="tm" style="background:'+rc+';left:'+(r[2]*100)+'%;top:'+(r[3]*100)+'%">'+no+'</i>';if(r[4])smk+=dot;else mk+=dot;}
      rr.push(['<b style="display:inline-block;width:15px;height:15px;border-radius:50%;background:'+rc+';color:#fff;font-size:10px;line-height:15px;text-align:center;margin-right:4px">'+no+'</b><em style="font-style:normal;white-space:nowrap">'+k+'</em>',n,sk?'미시공':(wk?'시공':'재사용')]);});
    var right=zd?
      ('<div class="h2">마감재</div>'+rws('',['면','종류','자재명','색'],(zd.fins||[]).map(function(f){return [esc(f.surf||''),f.kind?esc(f.kind):'종류 미지정',esc(f.name||''),f.rgb?'<i style="display:inline-block;width:16px;height:9px;border:1px solid #b9bfc8;border-radius:2px;vertical-align:middle;background:rgb('+f.rgb.join(',')+')"></i>':'—'];}),'이 장면에서 읽힌 것이 없습니다',[.7,.8,3,.5])
       +(rr.length?'<div class="h2 re" style="margin-top:8px">재사용 목록</div>'+rws('re',['구분','항목','비고'],rr,'',[1.9,3,.8]):'')
       )
      :('<div class="h2">마감재</div>'+tb('',['면','종류','자재명','색'],'제안서를 한 번 만들면 여기에 채워집니다'));
    var atg=tg.concat(stg);
    if(atg.length)right+='<div class="h2" style="margin-top:8px">설명</div>'+rws('',['번호','내용'],atg.map(function(t,k){return [String(k+1),esc(t.text)];}),'',[.5,4]);
    var fxb='';
    if(sb&&fxs.length){var fcard=function(x,c){return '<div class="'+c+'"><div class="tb2">'+(x.img?'<img style="object-fit:contain" src="'+esc(x.img)+'" onerror="this.remove()">':'소스 사진')+'</div><p>'+esc(x.name)+'</p></div>';};
      var est=12+11*((zd&&zd.fins||[]).length)+(rr.length?12+7*rr.length:0)+(atg.length?12+7*atg.length:0),rowh=33,f1=(est+Math.ceil(fxs.length/4)*rowh<=140)?fxs:fxs.slice(0,Math.max(Math.floor((88-est)/rowh),0)*4),f2=fxs.slice(f1.length);
      if(f1.length)right+='<div class="tr" style="margin-top:8px">'+f1.map(function(x){return fcard(x,'tc');}).join('')+'</div>';
      var wide=est<=86;
      if(f2.length)fxb='<div class="tr'+(wide?' wb':'')+'" style="flex:none;width:'+(wide?'119%':'40.9%')+';position:relative;z-index:2;margin-top:0">'+f2.map(function(x){return fcard(x,wide?'tc lc':(f2.length<=8?'tc':'tc n5'));}).join('')+'</div>';}
    out.push('<div class="pg">'+top(z.name)+'<div class="pb"><div class="pl"'+(sb?' style="gap:1.2%'+(fxb.indexOf(' wb"')>0?';overflow:visible':'')+'"':'')+'>'+im('cov z',S.shots.zones[z.name],z.name+(sb?'-1':''),'장면 <b>'+esc(z.name)+'</b> 의 화면이 들어갑니다').replace(/<.div>$/,mk+'</div>')+(sb?'<div style="display:flex;gap:1.6%;align-items:flex-start"><div style="width:57.5%;flex:none;display:flex;flex-direction:column">'+im('cov z',S.shots.zones[sb.name],sb.name,'장면 <b>'+esc(sb.name)+'</b>').replace(/<.div>$/,smk+'</div>')+'</div>'+fxb+'</div>':row+fxr)+(sb?nt.replace('class="nt"','class="nt c"'):nt)+'</div><div class="pr">'+right+'</div></div>'+ft()+'</div>');
  });
  function furnLay(nfin,nsp,nfx,note,hasPm,pmw,shape){var fin=nfin>0?14+9.5*nfin:0,sper=(nsp==3||nsp==5||nsp==6)?3:2,sph=nsp<=2?33:(nsp==4?25:22),rows=Math.ceil(nsp/sper),sp=nsp>0?11+rows*(sph+9.4)+(rows-1)*2.5:0,fr=Math.ceil(nfx/4),fx=nfx>0?3+fr*27.5+(fr-1)*2.5:0,nt=0;
    note=(note||'').replace(/^ +| +$/g,'');if(note){nt=14.5;note.split(String.fromCharCode(10)).forEach(function(l){nt+=5.6*Math.max(Math.ceil(l.length/30),1);});}
    var pmh=function(w){return hasPm?12.5+109*w/100/1.7:0;};
    if(fin+sp+fx+nt+pmh(pmw)<=160)return [null,pmw];
    var mode=null;if(nsp>0&&shape&&(shape=='pair'?nsp<=6:nsp<=4))mode=shape;
    var rest=fin+(mode?0:sp)+fx+nt;if(!hasPm)return [mode,pmw];
    var ws=mode?[100,72,52]:[pmw,72,52].filter(function(x,i,a){return x<=pmw&&a.indexOf(x)==i;}),w=null;ws.forEach(function(x){if(w===null&&rest+pmh(x)<=160)w=x;});
    return [mode,w];}
  function pmap(f,w){var pm=f.pmark;if(!pm||!pm.polys||!S.shots.plan||!w)return '';
    return '<div class="h2" style="border-color:#e8532b;margin-top:8px">위치</div><div style="position:relative;width:'+w+'%;border:1px solid #c9ced6;border-radius:3px;overflow:hidden;background:#fff"><img style="display:block;width:100%" src="'+esc(S.shots.plan)+'" onerror="this.parentNode.remove()"><svg style="position:absolute;left:0;top:0;width:100%;height:100%" viewBox="0 0 100 100" preserveAspectRatio="none">'+pm.polys.map(function(p){return '<polygon points="'+p.map(function(q){return (q[0]*100).toFixed(2)+','+(q[1]*100).toFixed(2);}).join(' ')+'" fill="#e8532b" fill-opacity=".6" stroke="#b8320f" stroke-width=".5"/>';}).join('')+'</svg><i style="position:absolute;left:'+pm.x*100+'%;top:'+pm.y*100+'%;width:30px;height:30px;margin:-15px 0 0 -15px;border:2px solid #e8532b;border-radius:50%;box-sizing:border-box"></i></div>';}
  function chip(m){return m?'<i style="display:inline-block;width:16px;height:9px;border:1px solid #b9bfc8;border-radius:2px;vertical-align:middle;background:rgb('+m[1].join(',')+')"></i>':'';}
  (S.furn||[]).forEach(function(f){
    var mk='',rows='',fin='',sv='';
    var imk='';
    (f.specials||[]).forEach(function(sp){var g=sp[2];if(!g)return;if(g.ix!==undefined){imk+='<i class="tm" style="border-radius:3px;background:#d9641a;left:'+Math.max(2,Math.min(98,g.ix*100))+'%;top:'+Math.max(3,Math.min(97,g.iy*100))+'%">'+sp[0]+'</i>';return;}var cl=function(v){return Math.max(0.03,Math.min(0.97,v));};
      sv+='<polygon points="'+g.poly.map(function(q){return (q[0]*260).toFixed(1)+','+(q[1]*100).toFixed(1);}).join(' ')+'" fill="#f08a24" fill-opacity=".45" stroke="#d9641a" stroke-width=".6"/><line x1="'+cl(g.from[0])*260+'" y1="'+cl(g.from[1])*100+'" x2="'+cl(g.to[0])*260+'" y2="'+cl(g.to[1])*100+'" stroke="#d9641a" stroke-width="1.6" stroke-linecap="round"/>';
      mk+='<i class="tm" style="border-radius:3px;background:#d9641a;left:'+cl(g.from[0])*100+'%;top:'+Math.max(6,Math.min(94,g.from[1]*100))+'%">'+sp[0]+'</i>';});
    var rz='';(f.rearz||[]).forEach(function(p){rz+='<polygon points="'+p.map(function(q){return (q[0]*260).toFixed(1)+','+(q[1]*100).toFixed(1);}).join(' ')+'" fill="url(#rzp)" stroke="#1f66d1" stroke-width=".5"/>';});
    if(rz)sv='<defs><pattern id="rzp" width="3.2" height="3.2" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><line x1="0" y1="0" x2="0" y2="3.2" stroke="#1f66d1" stroke-width=".9"/></pattern></defs>'+rz+sv;
    var tv='';
    f.items.forEach(function(t){rows+='<div><span><b class="tm" style="position:static;display:inline-block;margin:0 3px 0 0">'+t.no+'</b>'+esc(t.type)+'</span><span>'+esc(t.name)+'</span><span>'+(esc(CODES[t.key]||'')||'—')+'</span></div>';});
    var fxh=ffx(f);var nfx=(fxh.match(/class="tc/g)||[]).length,nsp=(f.specials||[]).length,pmOk=!!(f.pmark&&f.pmark.polys&&S.shots.plan),leftPm=pmOk&&!(f.kind=='중문'||f.iso2cap),hasPm=pmOk&&!leftPm;          // 위치 그림은 왼쪽 아래에 (붙박이장·중문은 오른쪽 칸 그대로)
    if(leftPm)tv='<div style="flex:none;width:70%;align-self:flex-start">'+pmap(f,100).replace('margin-top:8px','margin-top:0')+'</div>';
    var spcard=function(sp,w,ar){return '<div class="tc" style="width:'+w+'%"><div class="tb2" style="aspect-ratio:'+ar+';border-color:#e7c3ad;background:#fffaf6"><b style="background:#d9641a;border-radius:3px">'+sp[0]+'</b>그 방향에서 본 사진'+(sp[3]?'<img style="object-fit:contain;background:#fffaf6" src="'+esc(sp[3])+'" onerror="this.remove()">':'')+'</div><p>'+esc(sp[1])+'</p></div>';};
    ((f.finx&&f.finx.length?f.finx.map(function(q){return ['도어 색상 · '+q[0],q[1]];}):[[f.kind=='가구'?'주 색상':(f.kind=='중문'?'프레임 색상':'도어 색상'),f.door]]).concat([['유리',f.glass],['상판 색상',f.top],['오픈장 · 우드 칸 색상',f.niche],['포인트 색상',f.wood],['포인트 색상 2',f.wood2]])).forEach(function(r){if(r[1])fin+='<div><span>'+r[0]+'</span><span style="flex:2">'+esc(r[1][0])+'</span><span style="flex:.5">'+chip(r[1])+'</span></div>';});
    var nfin=(fin.match(/<div><span>/g)||[]).length;
    var lay=furnLay(nfin,nsp,nfx,f.note,hasPm,nsp==0?100:(nsp<=2?72:52),(f.kind=='중문'||f.iso2cap)?null:(f.iso2?'pair':'single'));
    var sph2='<div class="h2" style="border-color:#d9641a">특이사항</div>';
    if(lay[0]=='pair'){var cw=Math.min((100-1.6*(nsp-1))/nsp,28);tv+='<div style="flex:none">'+sph2+'<div class="tr" style="margin-top:0">'+f.specials.map(function(sp){return spcard(sp,cw,nsp<=4?'45/26':'3/2');}).join('')+'</div></div>';}
    else if(lay[0]=='single'){tv='<div style="display:flex;gap:2%;flex:none;align-items:flex-start"><div style="width:60%;flex:none">'+tv.replace('width:70%;','width:100%;')+'</div><div style="flex:1;min-width:0">'+sph2+'<div class="tr" style="margin-top:0">'+f.specials.map(function(sp){return spcard(sp,48,nsp<=2?'29/30':'29/18');}).join('')+'</div></div></div>';}
    out.push('<div class="pg">'+top('가구 · '+f.name)+'<div class="pb"><div class="pl">'+(f.iso2&&!f.iso2cap?'<div style="display:flex;gap:4px;flex:none"><div class="im" style="flex:1;min-width:0;aspect-ratio:16/9;overflow:hidden"><span style="position:absolute;left:6px;top:4px;font-size:10px;color:#6a7380;z-index:3">'+(f.iso2cap?'문을 닫은 모습':'앞에서 본 모습')+'</span><img style="object-fit:fill" src="'+esc(f.iso)+'" onerror="this.remove()">'+imk+'</div><div class="im" style="flex:1;min-width:0;aspect-ratio:16/9;overflow:hidden"><span style="position:absolute;left:6px;top:4px;font-size:10px;color:#6a7380;z-index:3">'+esc(f.iso2cap||'뒤에서 본 모습')+'</span><img style="object-fit:fill" src="'+esc(f.iso2)+'" onerror="this.remove()"></div></div>':'<div class="im" style="flex:none;aspect-ratio:16/9;overflow:hidden">'+(f.iso?'<img style="object-fit:fill" src="'+esc(f.iso)+'" onerror="this.remove()">'+imk:'<span>이 가구만 따로 찍은 사진이 들어갑니다</span>')+'</div>')+(f.iso2cap?'<div class="im" style="flex:none;width:74%;aspect-ratio:16/9;overflow:hidden;align-self:flex-start"><span style="position:absolute;left:6px;top:4px;font-size:10px;color:#6a7380;z-index:3">'+esc(f.iso2cap)+'</span><img style="object-fit:fill" src="'+esc(f.iso2)+'" onerror="this.remove()"></div>':(f.kind=='중문'?'':tv))+'</div><div class="pr">'+(fin?'<div class="h2">마감</div><div class="tb"><div class="th"><span>구분</span><span style="flex:2">자재명</span><span style="flex:.5">색</span></div>'+fin+'</div>':'')+(nsp&&!lay[0]?sph2+'<div class="tr">'+f.specials.map(function(sp){return spcard(sp,48,'3/2');}).join('')+'</div>':'')+fxh+((f.note||'').replace(/^ +| +$/g,'')?'<div class="nt"><b>고객 요청 · 설명</b>'+esc(f.note).split(String.fromCharCode(10)).join('<br>')+'</div>':'')+(leftPm?'':pmap(f,lay[1]))+'</div></div>'+ft()+'</div>');
  });
  if((S.wood||[]).length){var wsh=S.wood.filter(function(w){return w.img&&['insul','base','mould'].indexOf(w.kind)<0;});
    var wdot=function(w,col,on,no){return (w.x===undefined||w.x===null)?'':'<i class="tm" style="background:'+(on?col:'#aab4c3')+';left:'+w.x*100+'%;top:'+w.y*100+'%;'+(on?'z-index:4;transform:scale(1.25)':'')+'">'+(no||w.no)+'</i>';};
    wsh.forEach(function(w){var same=wsh.filter(function(q){return q.name==w.name;}),tt='목공 · '+w.name+(same.length>1?' '+(same.indexOf(w)+1):''),wn='',wr='';
      wsh.forEach(function(q){wn+=wdot(q,'#1f66d1',q===w);});
      (w.fins||[]).forEach(function(f){wr+='<div><span>'+esc(f[0])+'</span><span style="flex:2">'+(f[1]?(typeof f[1]=='string'?esc(f[1]):esc(f[1][0])+' '+chip(f[1])):'—')+'</span></div>';});
      if(!wr)wr='<div><span>'+esc(w.name)+'</span><span style="flex:2">—</span></div>';
      out.push('<div class="pg">'+top(tt)+'<div class="pb"><div class="pl"><div class="im cov z"><span class="cp">'+w.no+' · '+esc(w.name)+'</span><img src="'+esc(w.img)+'" onerror="this.remove()"></div><div class="im" style="flex:none;aspect-ratio:1.7;width:66%">'+(S.shots.plan?'<img style="object-fit:contain;opacity:.8" src="'+esc(S.shots.plan)+'" onerror="this.remove()">':'<span>평면도</span>')+wn+'</div></div><div class="pr"><div class="h2" style="border-color:#1f66d1">색상</div><div class="tb"><div class="th" style="background:#1b4f9c"><span>항목</span><span style="flex:2">색상</span></div>'+wr+'</div></div></div>'+ft()+'</div>');});
    [['insul','단열','#e0679a','#b83a72'],['base','걸레받이','#ff1a1a','#d40000'],['mould','몰딩','#1a4dff','#0030d0']].forEach(function(K){
      var its=S.wood.filter(function(w){return w.kind==K[0];});if(!its.length)return;var ip='',inm='',iw='';
      its.forEach(function(w,i){(w.polys||[]).concat(w.poly?[w.poly]:[]).forEach(function(pl){ip+='<polygon points="'+pl.map(function(q){return (q[0]*100).toFixed(2)+','+(q[1]*100).toFixed(2);}).join(' ')+'" fill="'+K[2]+'" fill-opacity="'+(K[0]=='insul'?'.8':'1')+'" stroke="'+(K[0]=='insul'?K[3]:K[2])+'" stroke-width="'+(K[0]=='insul'?'2':'4')+'" vector-effect="non-scaling-stroke"/>';});
        if(K[0]=='insul'){inm+=wdot(w,K[2],true,i+1);if(w.note)iw+='<span style="margin-right:10px;white-space:nowrap"><b style="color:'+K[3]+'">'+(i+1)+'</b> '+esc(w.note)+'</span>';}
        else (w.fins||[]).forEach(function(f){if(f[1])iw+='<span style="margin-right:10px;white-space:nowrap">'+(typeof f[1]=='string'?esc(f[1]):esc(f[1][0])+' '+chip(f[1]))+'</span>';});});
      out.push('<div class="pg">'+top('목공 · '+K[1])+'<div class="pb" style="flex-direction:column;align-items:center;gap:1.5%"><div class="im" style="flex:none;aspect-ratio:1.7;height:84%">'+(S.shots.plan?'<img style="object-fit:contain;opacity:.8" src="'+esc(S.shots.plan)+'" onerror="this.remove()">':'<span>평면도</span>')+'<svg class="cv2" viewBox="0 0 100 100" preserveAspectRatio="none">'+ip+'</svg>'+inm+'</div><div style="font-size:9px;line-height:1.6;text-align:center;overflow:hidden">'+(K[0]=='insul'&&!iw?'':'<b style="color:'+K[3]+';margin-right:8px">'+(K[0]=='insul'?'단열 구간':K[1]+' 색상')+'</b>'+(iw||'—'))+'</div></div>'+ft()+'</div>');});}
  if((S.reusef||[]).length){var rp='',rn='',rr='';S.reusef.forEach(function(r){
      if(!r.poly||!r.poly.length||r.x===null||r.x===undefined){(r.pts&&r.pts.length?r.pts:((r.x===null||r.x===undefined)?[]:[[r.x,r.y]])).forEach(function(q){rn+='<i class="tm" style="background:'+(r.skip?'#d9822b':'#2f7f55')+';left:'+q[0]*100+'%;top:'+q[1]*100+'%">'+r.no+'</i>';});
        rr+='<div><span style="flex:.4">'+(r.no||'—')+'</span><span>'+esc(r.name)+'</span><span style="flex:1.6;white-space:nowrap">'+esc(r.size)+'</span><span style="flex:.6">'+(r.skip?'미시공':'재사용')+'</span></div>';return;}
      rp+='<polygon points="'+r.poly.map(function(q){return (q[0]*100).toFixed(2)+','+(q[1]*100).toFixed(2);}).join(' ')+'" fill="#3fb97a" fill-opacity=".5" stroke="#2f7f55" stroke-width="1.5" vector-effect="non-scaling-stroke"/>';
      rn+='<i class="tm" style="background:#2f7f55;left:'+r.x*100+'%;top:'+r.y*100+'%">'+r.no+'</i>';
      rr+='<div><span style="flex:.4">'+r.no+'</span><span>'+esc(r.name)+'</span><span style="flex:1.6;white-space:nowrap">'+esc(r.size)+'</span><span style="flex:.6">재사용</span></div>';});
    out.push('<div class="pg">'+top('재사용 항목')+'<div class="pb"><div class="pl">'+im('z',S.shots.plan,'','평면도 위에 재사용 항목 자리가 초록색으로 표시됩니다').replace(/<.div>$/,'<svg class="cv2" viewBox="0 0 100 100" preserveAspectRatio="none">'+rp+'</svg>'+rn+'</div>')+'<div class="nt" style="border-color:#cfe9da;background:#f1faf4"><b style="color:#2f7f55">재사용 항목</b>초록색으로 표시한 곳이 기존 것을 그대로 다시 쓰는 자리입니다</div></div><div class="pr"><div class="h2 re">재사용 항목</div><div class="tb"><div class="th re"><span style="flex:.4">번호</span><span>가구</span><span style="flex:1.6">내용</span><span style="flex:.6">비고</span></div>'+rr+'</div></div></div>'+ft()+'</div>');}
  [['스위치','sw','#1f66d1'],['콘센트','oc','#e8862b']].forEach(function(K){var E=S.elec||{},its=E[K[1]]||[];if(!its.length)return;
    var sw=K[1]=='sw',ln='',mk='',f=5.9;
    its.forEach(function(h){
      if(h.ln)ln+='<line x1="'+h.ln[0]*100+'" y1="'+h.ln[1]*100+'" x2="'+h.ln[2]*100+'" y2="'+h.ln[3]*100+'" stroke="'+K[2]+'" style="stroke-width:1px"/>';
      mk+='<b style="position:absolute;z-index:3;left:'+h.x*100+'%;top:'+h.y*100+'%;width:9px;height:9px;margin:-4.5px 0 0 -4.5px;border-radius:50%;background:'+K[2]+';box-shadow:0 0 0 1px #fff"></b>';
      if(h.lx===undefined||h.lx===null)return;
      var body='<b>'+esc(h.text)+'</b>';
      mk+='<span style="position:absolute;z-index:3;'+(h.side=='l'?'right:'+(100-h.lx*100)+'%':'left:'+h.lx*100+'%')+';top:'+h.ly*100+'%;white-space:nowrap;background:#fff;border:1px solid '+K[2]+';border-radius:2.4px;padding:.5px 3.2px;font-size:'+f+'px;line-height:8.8px;color:'+(sw?'#173f85':'#7a4a12')+';text-align:left">'+body+'</span>';});
    var leg=(sw?'파란 원 = 스위치':'주황 원 = 콘센트 · 한 자리에 여러 개면 한 줄에 같이 적음')+' &nbsp;|&nbsp; '+esc((E.sum||{})[K[1]]||'')+(((E.prod||{})[K[1]]||[]).length?' &nbsp;|&nbsp; '+E.prod[K[1]].map(esc).join(' · '):'');
    out.push('<div class="pg">'+top(K[0])+'<div class="pb" style="flex-direction:column;align-items:center;gap:1.5%"><div class="im" style="flex:none;border:none;overflow:visible;aspect-ratio:1.7;width:92.7%">'+(S.shots.plan?'<img style="object-fit:contain;opacity:.45" src="'+esc(S.shots.plan)+'" onerror="this.remove()">':'<span>평면도</span>')+'<svg class="cv2" viewBox="0 0 100 100" preserveAspectRatio="none">'+ln+'</svg>'+mk+'</div><div style="font-size:6.2px;color:#4c5562;align-self:flex-start;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:100%">'+leg+'</div></div>'+ft()+'</div>');});
  if((S.appl||[]).length){var ar='',ac='';S.appl.forEach(function(a){ac+='<div class="tc"><div class="tb2">확대 사진</div><p><b>'+esc(a.name)+'</b></p></div>';ar+='<div><span style="flex:2">'+esc(a.name)+'</span><span>'+(esc(CODES[a.key]||'')||'—')+'</span><span style="flex:.5;text-align:right">'+a.n+'</span></div>';});
    out.push('<div class="pg">'+top('가전')+'<div class="pb"><div class="pl"><div class="tr">'+ac+'</div></div><div class="pr"><div class="h2">가전 목록</div><div class="tb"><div class="th"><span style="flex:2">이름</span><span>품번</span><span style="flex:.5;text-align:right">수량</span></div>'+ar+'</div></div></div>'+ft()+'</div>');}
  // 쪽 빼기: 뺀 쪽은 미리보기와 제안서에서 빠지고, 쪽 번호를 다시 매긴다 (위쪽 "뺀 쪽"에서 되살린다)
  var hd=S.hide||[],ttl=out.map(function(h){var m=h.match(/<small>([^<]*)<.small>/);return m?m[1]:'표지';});
  PT=ttl.map(function(t){var d=document.createElement('i');d.innerHTML=t;return d.textContent;});
  var keep=[];out.forEach(function(h,k){if(hd.indexOf(PT[k])<0)keep.push(k);});
  if(!keep.length)keep=out.map(function(h,k){return k;});
  total=keep.length;
  var body=keep.map(function(k,i){return out[k].replace(/ · [0-9]+ . [0-9]+ 쪽/,' · '+(i+1)+' / '+total+' 쪽').replace(/<b>[0-9]+ . [0-9]+<.b><.div><.div>$/,'<b>'+(i+1)+' / '+total+'</b></div></div>').replace(/^<div class="pg">/,'<div class="pg"><a class="px" onclick="hidePg('+k+')">✕ 이 쪽 빼기</a>');}).join('');
  var gone=hd.filter(function(t){return PT.indexOf(t)>=0;});
  var hb=gone.length?'<div class="hb">뺀 쪽: '+gone.map(function(t){return '<a onclick="showPg('+PT.indexOf(t)+')">'+esc(t)+' ↩</a>';}).join(' ')+'</div>':'';
  (S.furn||[]).forEach(function(f,fi){var c=el('fon'+fi);if(c)c.checked=hd.indexOf('가구 · '+f.name)<0;});
  var y=el('pv').scrollTop;el('pv').innerHTML=hb+body;el('pv').scrollTop=y;pvFit();
  el('pn').textContent='모두 '+total+'쪽 · A4 가로'+' · 평면도·아이소는 지금 모델 그대로 · 구역 사진은 지난번에 만든 것';
}
var infoT=null;function keepInfo(){clearTimeout(infoT);infoT=setTimeout(function(){sketchup.info(JSON.stringify({company:el('company').value,client:el('client').value,addr:el('addr').value,period:el('period').value}));},500);}
['company','client','addr','period'].forEach(function(k){el(k).addEventListener('input',function(){pv();keepInfo();});});
S.zones.forEach(function(z,i){el('on'+i).addEventListener('change',function(){setTags(S.tags);});el('nt'+i).addEventListener('input',pv);});
window.addEventListener('focus',function(){sketchup.chk();});document.documentElement.addEventListener('mouseenter',function(){sketchup.chk();});
fxList();
window.pvReady=true;setTags(S.tags);setLogo(S.logo);
function refresh(){var zs=onZones(),off=[];S.zones.forEach(function(z,i){if(!el('on'+i).checked)off.push(z.name);});
  el('msg').textContent='모델을 다시 읽는 중입니다…';
  setTimeout(function(){sketchup.refresh(JSON.stringify({company:el('company').value,client:el('client').value,addr:el('addr').value,period:el('period').value,zones:zs,off:off,fnotes:fNotes(),codes:CODES}));},60);}
function go(){var zs=onZones(),off=[];S.zones.forEach(function(z,i){if(!el('on'+i).checked)off.push(z.name);});
  el('go').disabled=true;el('msg').textContent='화면을 캡처하는 중입니다… 잠시 기다려 주세요.';
  setTimeout(function(){sketchup.make(JSON.stringify({company:el('company').value,client:el('client').value,addr:el('addr').value,period:el('period').value,zones:zs,off:off,fnotes:fNotes(),codes:CODES}));},60);}
function openFolder(){sketchup.openfolder(el('client').value);}
function done(dir,pdf,tu,tt){el('go').disabled=false;if(dir){S.hasReal=false;reqReal();el('msg').innerHTML=(tt?'설명 '+tt+'개 중 '+tu+'개가 들어갔습니다'+(tu<tt?' (나머지는 보이는 장면이 없음). ':'. '):'')+(pdf?'PDF 로 만들어 열었습니다. ':'PDF 를 자동으로 못 만들어 브라우저에 열었습니다 (위쪽 "인쇄 · PDF로 저장" 버튼). ')+'<a href="#" id="fd">저장 폴더 열기</a>';el('fd').onclick=function(){sketchup.folder(dir);return false;};}else{el('msg').textContent='';}}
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

  # 제안서 폴더 열기: 제안서가 저장되는 폴더를 탐색기로 연다 (이 모델의 고객 폴더가 있으면 그 폴더, 없으면 모아 두는 폴더)
  def self.open_folder(client = nil)
    model = Sketchup.active_model
    co = company.to_s.gsub(%r{[\\/:*?"<>|]}, ' ').strip
    co = '다빈인테리어' if co.empty?
    base = File.join((ENV['USERPROFILE'] || Dir.home).tr('\\', '/'), 'Documents', "#{co} 제안서")
    safe = (client.nil? ? model.get_attribute(DICT, 'client', '') : client).to_s.gsub(%r{[\\/:*?"<>|]}, ' ').strip
    mine = File.join(base, safe.empty? ? '제안서' : "#{safe} 제안서")
    FileUtils.mkdir_p(base)
    dir = File.directory?(mine) ? mine : base
    UI.openURL('file:///' + dir.tr('\\', '/').gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23'))
  rescue StandardError => e
    log("제안서 폴더 열기 오류: #{e.class}: #{e.message}")
    UI.messagebox("폴더를 열지 못했습니다.\n#{e.message}")
  end

  # 장면 전체 삭제: 이 모델의 장면을 모두 지운다 (한 번 물어보고, 되돌리기 한 번으로 모두 살아난다)
  def self.clear_scenes
    model = Sketchup.active_model
    n = model.pages.size
    if n.zero?
      Sketchup.status_text = '지울 장면이 없습니다.'
      return
    end
    return unless UI.messagebox("장면 #{n}개를 모두 지울까요?\n(잘못 지웠으면 Ctrl+Z 한 번으로 되돌릴 수 있습니다)", MB_YESNO) == IDYES
    model.start_operation('장면 전체 삭제', true)
    model.pages.to_a.each { |pg| model.pages.erase(pg) if pg.valid? }
    model.commit_operation
    Sketchup.status_text = "장면 #{n}개를 지웠습니다."
  rescue StandardError => e
    model.abort_operation if model
    log("장면 전체 삭제 오류: #{e.class}: #{e.message}")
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
    cmd2 = UI::Command.new('장면 저장') { Sketchup.active_model.select_tool(DabinProposal::SceneTool.new) }
    icon2 = File.join(dir, 'scene.png')
    if File.exist?(icon2)
      cmd2.small_icon = icon2
      cmd2.large_icon = icon2
    end
    cmd2.tooltip = '장면 저장'
    cmd2.status_bar_text = '서 있을 자리의 바닥, 바라볼 쪽 바닥을 차례로 클릭하고 Enter 를 누르면 그 방향 장면(예: 거실 1) 한 장이 저장됩니다. Enter 전에 처음 선 쪽을 한 번 더 클릭하면 반대편(거실 1-2)까지 두 장이 저장됩니다. 눈높이 1200 · 시야 70 · 천장은 자동으로 켜집니다.'
    menu.add_item(cmd2)
    tb.add_item(cmd2)
    cmd3 = UI::Command.new('장면 전체 삭제') { DabinProposal.clear_scenes }
    icon3 = File.join(dir, 'scene_del.png')
    if File.exist?(icon3)
      cmd3.small_icon = icon3
      cmd3.large_icon = icon3
    end
    cmd3.tooltip = '장면 전체 삭제'
    cmd3.status_bar_text = '이 모델에 저장된 장면을 모두 지웁니다. 지우기 전에 한 번 물어보고, 잘못 지웠으면 Ctrl+Z 한 번으로 되돌립니다.'
    menu.add_item(cmd3)
    tb.add_item(cmd3)
    tb.restore
  end
end

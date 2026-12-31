# encoding: utf-8
# 아일랜드 단계 화면 (① 방향 · 거실 쪽 쓰임 → ② 상판 두께 → ③ 양쪽 마감 → ④ 걸레받이 → ⑤ 손잡이 → ⑥ 통 선택)
#   아일랜드 탭에서 네모 박스의 윗면을 누르면 열린다. 만드는 것은 지금 있는 아일랜드 만들기(Lower)를 그대로 불러 쓴다.
#   상부장 · 하부장 파일은 건드리지 않는다 — 이 파일은 아일랜드만 다룬다.
require 'json'

module DabinFurniture
  module IStep
    DICT = 'DabinFurniture' unless defined?(DICT)
    MM = 1.0 / 25.4 unless defined?(MM)
    remove_const(:VER) if const_defined?(:VER)
    VER = '2026-12-31u'.freeze
    TOPS = [12.0, 20.0, 30.0, 40.0, 50.0, 60.0].freeze unless defined?(TOPS)
    remove_const(:HANDS) if const_defined?(:HANDS)
    HANDS = { 'chan' => '목찬넬', 'bevel' => '빗각도어', 'knob' => '원형 손잡이', 'pull' => 'ㄷ자 손잡이' }.freeze          # (하부장 ⑤ 와 같은 네 가지)
    ADD = { 'door' => '문장', 'drawer' => '서랍장', 'sink' => '싱크볼', 'cook' => '인덕션', 'dish' => '식세기', 'mang' => '망장', 'rice' => '밥솥장', 'robo' => '로청장' }.freeze unless defined?(ADD)
    ONE = %w[sink cook dish rice robo].freeze unless defined?(ONE)
    HOOD_TAB = '후드'.freeze unless defined?(HOOD_TAB)          # 소스 보관함에서 후드를 가져오는 탭
          # 하나만 들어가는 것 (한 번 더 누르면 빠진다)

    # 소스 보관함 후드 탭의 후드들 (이름에 '아일랜드'가 들어간 것을 앞에). 보관함이 없으면 빈 목록
    def self.hoods
      return [] unless defined?(::DabinLibrary) && ::DabinLibrary.respond_to?(:items) && ::DabinLibrary.respond_to?(:root)
      root = ::DabinLibrary.root
      ::DabinLibrary.items(HOOD_TAB).map do |nm|
        png = File.join(root, HOOD_TAB, "#{nm}.png")
        img = File.exist?(png) ? 'file:///' + png.tr('\\', '/').gsub(' ', '%20').gsub('#', '%23') : nil
        { id: nm.to_s, name: nm.to_s, img: img, isl: nm.to_s.include?('아일랜드') }
      end.sort_by { |q| q[:isl] ? 0 : 1 }
    rescue StandardError
      []
    end

    # 윗면 모양이 반듯한 네모인가 (단이 진 모양 · ㄱ자는 예전 화면으로)
    def self.rect?(poly)
      return false unless poly.is_a?(Array) && poly.size == 4
      xs = poly.map { |p| p[0].to_f }.uniq.size; ys = poly.map { |p| p[1].to_f }.uniq.size
      xs == 2 && ys == 2
    rescue StandardError
      false
    end

    # 이 박스를 단계 화면으로 열 수 있으면 도구를, 아니면 nil
    def self.tool_for(box)
      return nil unless box.is_a?(Hash) && box[:plan].is_a?(Hash) && !box[:pendleg] && !box[:step]
      if box[:edit]          # 만들어 둔 아일랜드를 고친다: 예전 창이 아니라 이 단계 화면으로, 만들 때 고른 것 그대로 연다
        return nil unless box[:cfg].is_a?(Hash) && box[:cfg]['isl'].is_a?(Hash)
        recall(box)
      else
        return nil unless rect?(box[:poly2])
      end
      Tool.new(box)
    rescue StandardError => e
      DabinFurniture.log("아일랜드 단계 화면 열기 오류: #{e.class}: #{e.message}")
      nil
    end

    # 단계 화면에서만 고르는 것(후드 · 손잡이 · 거실 쪽 걸레받이 · 가전 제품)을 아일랜드 묶음에 적어 두고, 고칠 때 다시 불러온다
    KEEP = %w[isl_hood isl_handle isl_rhand isl_rkick isl_cookid isl_dishid isl_robo].freeze unless defined?(KEEP)

    def self.remember(g)
      return unless g && g.valid?
      h = {}
      KEEP.each { |k| v = Sketchup.read_default(DICT, k, nil); h[k] = v unless v.nil? }
      g.set_attribute(DICT, 'istep', h.to_json)
    rescue StandardError => e
      DabinFurniture.log("아일랜드 단계 설정 적기 오류: #{e.class}: #{e.message}")
    end

    def self.recall(box)
      g = (box[:ents] || []).first
      return unless g && g.valid?
      h = begin
        JSON.parse(g.get_attribute(DICT, 'istep').to_s)
      rescue StandardError
        nil
      end
      return unless h.is_a?(Hash)
      KEEP.each { |k| Sketchup.write_default(DICT, k, h[k]) if h.key?(k) }
    rescue StandardError => e
      DabinFurniture.log("아일랜드 단계 설정 불러오기 오류: #{e.class}: #{e.message}")
    end

    # 이 아일랜드 자리 위에 달아 둔 후드들 (고칠 때 예전 후드를 지우려고 찾는다)
    def self.hoods_over(model, pl, dd)
      et = DabinFurniture.et
      model.active_entities.grep(Sketchup::ComponentInstance).select do |i|
        next false unless i.valid? && i.get_attribute(DICT, 'kind') == 'islhood'
        c = i.bounds.center.transform(et)
        v = c - pl[:origin]
        x = (v % pl[:right]) / MM; y = (v % pl[:out]) / MM
        x > -50.0 && x < pl[:w].to_f + 50.0 && y > -50.0 && y < dd.to_f + 50.0
      end
    rescue StandardError
      []
    end

    class Tool < DabinFurniture::Lower::Tool
      LW = DabinFurniture::Lower unless defined?(LW)

      def initialize(box)
        super
        @p0 = box[:plan]; @w0 = box[:plan][:w].to_f; @d0 = box[:d].to_f
        @side = 's'
        @open = 1
        @sel = -1
        @hleg = 'f'         # ⑤에서 손잡이를 고르는 장
        @show = ''          # ⑥에서 제품 고르기를 펼친 종류 (sink · cook · dish · robo · hood)
        @hood = Sketchup.read_default(DICT, 'isl_hood', 'none').to_s          # 인덕션 위 후드 (소스 보관함의 후드 이름 · 없으면 none)
        @cookid = Sketchup.read_default(DICT, 'isl_cookid', '').to_s
        @dishid = Sketchup.read_default(DICT, 'isl_dishid', '').to_s
        @leg = 'f'          # ⑥에서 만지는 장: f = 주방 쪽 장 · r = 거실 쪽 수납장
        @note = ''
        h = Sketchup.read_default(DICT, 'isl_handle', 'chan').to_s
        @hand = HANDS.key?(h) ? h : 'chan'
        rh = Sketchup.read_default(DICT, 'isl_rhand', 'same').to_s
        @rhand = %w[push chan knob pull].include?(rh) ? rh : 'push'          # (거실 쪽 수납장은 기본이 푸시 — 손잡이 없이 눌러서 연다)
        sv = Sketchup.read_default(DICT, 'isl_seat', 'back').to_s          # 예전 창의 '끝 자리'(왼쪽 · 오른쪽) · '뒤 문장'은 이 화면에 없다 → 의자 자리로 읽는다
        if %w[l r door].include?(sv)
          Sketchup.write_default(DICT, 'isl_seat', 'back'); Sketchup.write_default(DICT, 'isl_rw', -1)
        end
      end

      # 앞(주방 쪽 · 문) 을 박스의 어느 변으로 볼지: s = 인식했을 때 화면 아래쪽 변, n = 위, e = 오른쪽, w = 왼쪽
      def turn(s)
        r = @p0[:right]; o = @p0[:out]; og = @p0[:origin]
        pl, d = case s
                when 'n' then [{ origin: og.offset(r, @w0 * MM).offset(o, @d0 * MM), right: r.reverse, out: o.reverse, w: @w0 }, @d0]
                when 'e' then [{ origin: og.offset(o, @d0 * MM), right: o.reverse, out: r, w: @d0 }, @w0]
                when 'w' then [{ origin: og.offset(r, @w0 * MM), right: o, out: r.reverse, w: @d0 }, @w0]
                else [{ origin: og, right: r, out: o, w: @w0 }, @d0]
                end
        @side = %w[n e w].include?(s) ? s : 's'
        @box[:plan] = @p0.merge(pl); @box[:d] = d
        @found = LW.find_dishes(Sketchup.active_model, plan, @box[:d])
        refit
      end

      # 넣어 둔 통이 없거나 지금 가로에 다 안 들어가면 문장으로 자동으로 채운다
      def refit
        r = begin
          result
        rescue StandardError
          nil
        end
        return unless LW.mods.empty? || (r && r[:error].to_s.include?('칸이'))
        one = begin
          LW.calc(opts.merge(mods: [{ t: 'door', w: 0.0, n: 3, dn: 0 }]), plan[:w], @box[:h], @box[:d])[:mods].map { |q| q[:x1] - q[:x0] }.first
        rescue StandardError
          nil
        end
        LW.save_mods(LW.auto_mods(one || plan[:w]))
      end

      def opts
        o = super
        o[:handle] = @hand if HANDS.key?(@hand)
        # ⑥에서 고른 가전 제품 (인덕션 · 식기세척기) — 다빈 가전의 고른 값은 바꾸지 않고 이 아일랜드에만 쓴다
        if !@cookid.empty? && defined?(::DabinAppliance::Cook) && (cf = ::DabinAppliance::Cook.find(@cookid))
          o[:cook] = (o[:cook] || ::DabinAppliance::Cook.pick).merge(fam: cf, color: cf[:color])
        end
        o[:dish] = (LW.dish(@dishid) || o[:dish]) unless @dishid.empty?
        if o[:isl]                                   # 거실 쪽 수납장의 손잡이 (⑤에서 따로 고른다): 원형 · ㄷ자는 문이 상판 밑까지, 목찬넬은 문 위 틈 30
          eh = rear_hand
          o[:isl] = o[:isl].merge(rnc: %w[push knob pull].include?(eh), rh: eh, nc: %w[knob pull].include?(@hand))      # (주방 쪽도 원형 · ㄷ자면 목찬넬 없이 문이 상판 밑까지)
          o[:bevel] = true if @hand == 'bevel'
          o[:czh] = eh
        end
        o[:isl] = o[:isl].merge(rk: (Sketchup.read_default(DICT, 'isl_rkick', 0).to_i == 1 ? o[:kick_h].to_f : 0.0)) if o[:isl]      # 거실 쪽 장의 걸레받이 (④에서 따로 고른다)
        o
      end

      def activate
        @view = Sketchup.active_model.active_view
        @found = LW.find_dishes(Sketchup.active_model, plan, @box[:d])
        @rexp = nil; @ends = nil
        refit
        DabinFurniture::Hub.enter(self)
        DabinFurniture::Hub.box = @box
        Panel.show(self)
        help
        @view.invalidate
        DabinFurniture.log("아일랜드 단계: 박스 #{@w0.round}×#{@box[:h].round}×#{@d0.round} 설정창 띄움 (#{VER})")
      rescue StandardError => e
        DabinFurniture.log("아일랜드 단계 도구 켜기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(5).join(' | ')}")
      end

      def deactivate(view)
        @done = true
        Panel.drop(self)
        DabinFurniture::Hub.idle_page if %w[lower island].include?(DabinFurniture::Hub.mode)
        DabinFurniture::Hub.leave(self)
        view.invalidate
      end

      def help
        Sketchup.status_text = '아일랜드: 설정창에서 고르면 박스에 미리보기가 바뀝니다. | Enter = 만들기 | Esc = 취소'
      end

      def changed
        Panel.push(self)
        (@view || Sketchup.active_model.active_view).invalidate
      end

      def done?; @done ? true : false; end

      # 만들기: 아일랜드를 만든 뒤, 후드를 골라 두었으면 인덕션 한가운데 위 천장에 붙여 건다
      def commit
        return if @done
        hp = begin
          hood_plan
        rescue StandardError => e
          DabinFurniture.log("아일랜드 후드 자리 계산 오류: #{e.class}: #{e.message}")
          nil
        end
        was = @box[:edit] ? true : false
        pl0 = plan; d0 = @box[:d].to_f
        super
        return unless @done
        IStep.remember(LW::Build.last) if defined?(LW::Build) && LW::Build.respond_to?(:last)
        if was                                     # 고치기: 전에 달아 둔 후드는 지우고 (후드를 다시 골랐으면 새로 단다)
          old = IStep.hoods_over(Sketchup.active_model, pl0, d0)
          unless old.empty?
            m = Sketchup.active_model
            m.start_operation('아일랜드 후드 떼기', true, false, true)
            m.active_entities.erase_entities(old)
            m.commit_operation
          end
        end
        hang_hood(hp) if hp
      end

      # 후드를 걸 자리 (만들기 전에 정해 둔다): 인덕션 한가운데 · 박스 자리 · 높이
      def hood_plan
        return nil if @hood == 'none' || @hood.to_s.empty?
        res = result
        return nil if res[:error]
        ck = (res[:cooks] || []).first
        unless ck                                  # 인덕션 제품을 못 읽었으면 인덕션장 통의 한가운데로
          m = (res[:mods] || []).find { |q| q[:t].to_s == 'cook' }
          return nil unless m
          il = opts[:isl] || {}
          r = use_of(il) == 'none' ? 0.0 : [il[:sd].to_f, @box[:d] - 350.0].min
          ck = { xc: (m[:x0] + m[:x1]) / 2.0, dcen: r + (@box[:d] - r) / 2.0 }
        end
        { name: @hood, xc: ck[:xc].to_f, dcen: ck[:dcen].to_f, plan: plan, h: @box[:h].to_f }
      end

      def hang_hood(hp)
        model = Sketchup.active_model
        path = File.join(::DabinLibrary.root, HOOD_TAB, "#{hp[:name]}.skp")
        return unless File.exist?(path)
        pl = hp[:plan]
        base = pl[:origin].offset(pl[:right], hp[:xc] * MM).offset(pl[:out], hp[:dcen] * MM)      # 인덕션 한가운데 (바닥 높이)
        # 층고: 인덕션 위로 똑바로 올려다봐서 처음 만나는 면(천장)까지. 천장이 없으면 상판에서 750 띄운다
        from = base.offset(Z_AXIS, (hp[:h] + 30.0) * MM)
        # 천장은 작업할 때 꺼 두는 태그라서, 꺼져 있어도 찾는다 (빛 무늬는 건너뛴다)
        hit = nil
        6.times do
          h = model.raytest([from, Z_AXIS], false)
          break unless h
          glow = h[1].any? { |x| x.respond_to?(:get_attribute) && (x.get_attribute('DabinLight', 'glow') || x.get_attribute('DabinCove', 'glow') || x.get_attribute('DabinCove', 'cove')) }
          unless glow
            hit = h
            break
          end
          from = h[0].offset(Z_AXIS, 1.0 * MM)
        end
        ceil = hit ? (hit[0].z - pl[:origin].z).to_f / MM : nil
        model.start_operation('아일랜드 후드 달기', true, false, true)      # 바로 앞의 '아일랜드 만들기'에 이어 붙인다 → 되돌리기 한 번에 가구와 후드가 같이 사라진다
        d = begin
          model.definitions.load(path, allow_newer: true)
        rescue ArgumentError
          model.definitions.load(path)
        end
        raise '후드 소스를 불러오지 못했습니다.' unless d
        fr = nil
        if defined?(::DabinLibrary::Place) && ::DabinLibrary::Place.respond_to?(:frame)       # 보관함에 적어 둔 방향(어느 쪽이 뒤인지)대로 세운다
          back = ::DabinLibrary::Place.respond_to?(:memo) ? ::DabinLibrary::Place.memo(HOOD_TAB, hp[:name])['back'] : 0
          back = 0 unless back.is_a?(Integer)
          fr = ::DabinLibrary::Place.frame(d, Geom::Point3d.new(0, 0, 0), Geom::Vector3d.new(0, -1, 0), back, 0.0)
        end
        t0 = fr ? fr[:tr] : Geom::Transformation.new
        cs = fr ? fr[:corners] : (0..7).map { |i| d.bounds.corner(i) }
        xs = cs.map { |q| q.x.to_f }; ys = cs.map { |q| q.y.to_f }; zs = cs.map { |q| q.z.to_f }
        hh = (zs.max - zs.min) / MM
        top = ceil && ceil > hp[:h] + hh + 300.0 ? ceil : hp[:h] + 750.0 + hh          # 후드 맨 위 높이 (천장에 붙인다 · 천장이 너무 낮거나 없으면 상판 위 750 에 후드 밑이 오게)
        shift = Geom::Vector3d.new(-(xs.min + xs.max) / 2.0, -(ys.min + ys.max) / 2.0, top * MM - zs.max)
        tr = Geom::Transformation.axes(base, pl[:right], pl[:out].reverse, Z_AXIS)
        inst = model.active_entities.add_instance(d, DabinFurniture.et.inverse * tr * Geom::Transformation.translation(shift) * t0)
        inst.name = hp[:name]
        inst.set_attribute(DICT, 'kind', 'islhood')
        model.commit_operation
        DabinFurniture.log("아일랜드 후드: #{hp[:name]} · #{ceil ? "천장 #{ceil.round} 에 붙임" : '천장을 못 찾아 상판 위 750 에 맞춤'} · 후드 높이 #{hh.round}")
        Sketchup.status_text = ceil ? '후드를 인덕션 위 천장에 붙였습니다.' : '천장을 찾지 못해 후드를 상판 위 750 높이에 달았습니다. 천장을 그린 뒤 다시 만들면 천장에 붙습니다.'
      rescue StandardError => e
        model.abort_operation if model
        DabinFurniture.log("아일랜드 후드 달기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(3).join(' | ')}")
      end

      # 거실 쪽 수납장의 손잡이: 푸시(손잡이 없이 눌러서 열기) · 목찬넬 · 원형 · ㄷ자
      def rear_hand
        %w[push chan knob pull].include?(@rhand) ? @rhand : 'push'
      end

      GCOL = { 'sink' => [31, 111, 214], 'cook' => [201, 138, 0], 'dish' => [46, 153, 80], 'robo' => [122, 85, 199], 'mang' => [70, 120, 130], 'rice' => [150, 90, 60], 'drawer' => [60, 110, 170] }.freeze unless defined?(GCOL)

      # 박스 위 미리보기 — 하부장 단계 화면과 같은 방식: 윗면에 색만 칠한다 (선 · 글자 없이).
      #   진한 파랑 = 주방 쪽 장 · 주황 = 의자 자리 · 보라 = 거실 쪽 수납 · 회색 = 막은 쪽. 통 모습(앞면의 문 모양)은 ⑥ 통 선택에서만
      def draw(view)
        res = result
        o = opts
        il = o[:isl] || {}
        ly = res[:isl] || {}
        w = plan[:w].to_f; dd = @box[:d].to_f; z = @box[:h] + 2.0
        u = use_of(il)
        r = u == 'none' ? 0.0 : [il[:sd].to_f, dd - 350.0].min
        fill = lambda do |x0, x1, d0, d1, col, zz|
          next if x1 - x0 < 1.0 || d1 - d0 < 1.0
          view.drawing_color = Sketchup::Color.new(col[0], col[1], col[2], col[3] || 240)
          view.draw(GL_POLYGON, [world(x0, d0, zz), world(x1, d0, zz), world(x1, d1, zz), world(x0, d1, zz)])
        end
        view.line_stipple = ''
        fill.call(0.0, w, r, dd, [36, 102, 217, 235], z)
        case u
        when 'none' then fill.call(0.0, w, 0.0, 30.0, [163, 168, 176], z + 0.5)
        when 'seat' then fill.call(0.0, w, 0.0, r, [233, 176, 106], z)
        when 'store' then fill.call(0.0, w, 0.0, r, [183, 155, 230], z)
        else
          if ly[:s0] && ly[:g0]
            fill.call(ly[:g0].to_f, ly[:g1].to_f, 0.0, r, [183, 155, 230], z)          # g = 거실 쪽 수납장
            fill.call(ly[:s0].to_f, ly[:s1].to_f, 0.0, r, [233, 176, 106], z)          # s = 의자 자리 (rw = 의자 자리 폭)
          else
            fill.call(0.0, w, 0.0, r, [233, 176, 106], z)
          end
        end
        return unless @open == 6 && !res[:error]
        if @leg == 'r' && %w[store mix].include?(u)          # 거실 쪽 수납장을 만지는 중: 박스의 거실 쪽 면에 통 모양
          zl = il[:rk].to_f > 0.0 ? 100.0 : 4.0; zh = @box[:h] - o[:top_t].to_f - (il[:rnc] ? 4.0 : 30.0)
          ((res[:rear] || {})[:cells] || []).each_with_index do |m, i|
            xa = w - m[:x1]; xb = w - m[:x0]
            fq = [world(xa, -1.0, zl), world(xb, -1.0, zl), world(xb, -1.0, zh), world(xa, -1.0, zh)]
            view.drawing_color = Sketchup::Color.new(143, 111, 214, i == @sel ? 150 : 70)
            view.draw(GL_POLYGON, fq)
            view.line_width = i == @sel ? 2 : 1
            view.drawing_color = Sketchup::Color.new(107, 79, 180)
            view.draw(GL_LINE_LOOP, fq)
          end
          return
        end
        zlo = il[:nk] ? 4.0 : 100.0
        zhi = @box[:h] - o[:top_t].to_f - (%w[knob pull].include?(@hand) ? 4.0 : 30.0)
        (res[:mods] || []).each_with_index do |m, i|
          t = m[:t].to_s
          cw = m[:x1] - m[:x0]
          n = %w[door sink rice].include?(t) ? (m[:dn].to_i > 0 ? m[:dn].to_i : (cw > 560.0 ? 2 : 1)) : 1
          rows = t == 'cook' ? 2 : (t == 'drawer' ? (m[:n].to_i == 2 ? 2 : 3) : 1)
          c = GCOL[t]
          cur = i == @sel
          n.times do |k|
            xa = m[:x0] + cw * k / n.to_f; xb = m[:x0] + cw * (k + 1) / n.to_f
            rows.times do |rw|
              z0 = zlo + (zhi - zlo) * rw / rows.to_f; z1 = zlo + (zhi - zlo) * (rw + 1) / rows.to_f
              fq = [world(xa, dd + 1.0, z0), world(xb, dd + 1.0, z0), world(xb, dd + 1.0, z1), world(xa, dd + 1.0, z1)]
              view.drawing_color = c ? Sketchup::Color.new(c[0], c[1], c[2], cur ? 150 : 80) : Sketchup::Color.new(40, 110, 230, cur ? 130 : 45)
              view.draw(GL_POLYGON, fq)
              view.line_width = cur ? 2 : 1
              view.drawing_color = c ? Sketchup::Color.new(*c) : Sketchup::Color.new(30, 90, 200)
              view.draw(GL_LINE_LOOP, fq)
            end
          end
        end
      rescue StandardError => e
        DabinFurniture.log("아일랜드 단계 미리보기 오류: #{e.class}: #{e.message}")
      end

      # 거실 쪽 쓰임: none 막기 · seat 의자 자리 · store 수납 · mix 의자 + 수납
      def use_of(il)
        return 'none' if il[:seat].to_s == 'none'
        rw = il[:rw].to_f
        rw < 0 ? 'seat' : (rw < 0.5 ? 'store' : 'mix')
      end

      def istate
        o = opts
        res = result
        il = o[:isl] || {}
        ly = res[:isl] || {}
        jj = 0
        cfg_idx = (res[:mods] || []).map { |m| o[:mods][jj] && o[:mods][jj][:t].to_s == m[:t].to_s ? (jj += 1; jj - 1) : nil }      # 화면의 통 → 저장된 통 목록 번호
        rl = il[:rmods] || []
        { ver: VER, W: @w0.round, D: @d0.round, H: @box[:h].round, front: @side, use: use_of(il), sd: il[:sd].to_f.round, rw: il[:rw].to_f.round, rs: il[:rs].to_s,
          full: ly[:full].to_f.round, xa: ((res[:mods] || []).first || {})[:x0].to_f.round(1), lay: (ly[:s0] && ly[:g0] ? { s0: ly[:s0].to_f.round, s1: ly[:s1].to_f.round, g0: ly[:g0].to_f.round, g1: ly[:g1].to_f.round } : nil), tt: o[:top_t].to_f.round, tops: TOPS.map(&:round), side: (il[:side].to_s == 'ep' ? (DabinFurniture.ep_back? ? 'epb' : 'epf') : il[:side].to_s), kick: il[:nk] ? 0 : 1, rkick: il[:rk].to_f > 0.0 ? 1 : 0, hand: @hand, hands: HANDS, rhand: @rhand, reh: rear_hand, hleg: @hleg, add: ADD,
          cells: (res[:mods] || []).each_with_index.map { |m, i|
            fr = (res[:parts] || []).select { |q| q[1].to_s == 'door' && q[8] != :rear && q[0].to_s.start_with?("#{i + 1}번 ") }
                                    .map { |q| [(q[2] - m[:x0]).round(1), (q[3] - m[:x0]).round(1), q[6].round(1), q[7].round(1), (q[0].to_s.include?(' 문 ') ? 'd' : 'w')] }
            cm = (ci = cfg_idx[i]) ? o[:mods][ci] : nil
            { t: m[:t].to_s, w: (m[:x1] - m[:x0]).round(1), n: (cm ? cm[:n].to_i : m[:n].to_i), dn: (cm ? cm[:dn].to_i : m[:dn].to_i), cw: (cm ? cm[:w].to_f.round : -1), name: (LW::TYPES[m[:t].to_s] || '마감판'), fr: fr } },
          sinkw: (o[:sink] && o[:sink][:fam] ? o[:sink][:fam][:iw].to_f.round : 0),
          rcells: ((res[:rear] || {})[:cells] || []).each_with_index.map { |m, i|
            fr = (res[:parts] || []).select { |q| q[1].to_s == 'door' && q[8] == :rear && q[0].to_s.start_with?("뒤 #{i + 1}번 ") }
                                    .map { |q| [(plan[:w] - q[3] - m[:x0]).round(1), (plan[:w] - q[2] - m[:x0]).round(1), q[6].round(1), q[7].round(1), (q[0].to_s.include?(' 문 ') ? 'd' : 'w')] }
            rm = rl.size == ((res[:rear] || {})[:cells] || []).size ? rl[i] : nil
            { t: m[:t].to_s, w: (m[:x1] - m[:x0]).round(1), n: (rm ? rm[:n].to_i : 3), dn: (rm ? rm[:dn].to_i : 0), cw: (rm ? rm[:w].to_f.round : 0), name: (LW::TYPES[m[:t].to_s] || '마감판'), fr: fr } },
          leg: (%w[store mix].include?(use_of(il)) ? @leg : 'f'), rnc: il[:rnc] ? 1 : 0,
          sinks: (@sinks ||= (defined?(DabinFurniture::LStep) && DabinFurniture::LStep.respond_to?(:sinks) ? DabinFurniture::LStep.sinks : [])),
          faucets: (@faucets ||= (defined?(DabinFurniture::LStep) && DabinFurniture::LStep.respond_to?(:faucets) ? DabinFurniture::LStep.faucets : [])),
          appl: (@appl ||= (defined?(DabinFurniture::LStep) && DabinFurniture::LStep.respond_to?(:appl) ? DabinFurniture::LStep.appl : { cook: [], dish: [], robo: [] })),
          sink: (o[:sink] ? o[:sink][:id].to_s : 'none'), faucet: (o[:faucet] || 'none').to_s,
          hoods: (@hoods ||= IStep.hoods), hood: ((@hoods || []).any? { |q| q[:id] == @hood } ? @hood : 'none'),
          cookid: (o[:cook] && o[:cook][:fam] ? o[:cook][:fam][:id].to_s : @cookid), dishid: (o[:dish] ? o[:dish][:id].to_s : @dishid), roboid: (!o[:robo_put] ? 'none' : (o[:robo] ? o[:robo][:id].to_s : 'none')), show: @show,
          have: o[:mods].map { |m| m[:t].to_s }.uniq, open: @open, sel: @sel, error: res[:error], note: @note }
      end

      # 화면의 통 번호 → 저장된 통 목록의 번호
      def mod_index(k)
        res = result
        list = opts[:mods]
        j = 0
        map = (res[:mods] || []).map do |m|
          if list[j] && list[j][:t].to_s == m[:t].to_s then j += 1; j - 1
          end
        end
        map[k]
      end

      # 이 통 목록이 지금 가로에 다 들어가는가 (자동으로 나뉘는 통이 300 보다 좁아지지 않게)
      def fits?(list)
        was = LW.mods
        LW.save_mods(list)
        r = begin
          result
        rescue StandardError
          nil
        end
        LW.save_mods(was)
        r && !r[:error] && (r[:mods] || []).all? { |m| m[:t].to_s == 'mang' || m[:x1] - m[:x0] >= 299.0 } ? true : false
      end

      # 문장이 반통으로 여러 개 나란히 서지 않게: 자동 문장이 반통(550 이하)이 되면 문장 수를 줄여 문 두 짝 한 통으로 만든다
      def tidy_doors
        8.times do
          r = result
          break if r[:error]
          list = LW.mods.map(&:dup)
          au = list.each_index.select { |k| list[k][:t].to_s == 'door' && list[k][:w].to_f <= 0.0 }
          break if au.size < 2
          nar = (r[:mods] || []).any? { |m| m[:t].to_s == 'door' && m[:x1] - m[:x0] <= 550.0 }          # (550 이하면 문 한 짝짜리 반통이 된다)
          break unless nar
          list.delete_at(au.last)
          break unless fits?(list)
          LW.save_mods(list)
        end
      rescue StandardError
        nil
      end

      # 통을 빼고 나서 문장 하나가 너무 넓어지면(1000 넘게) 문장을 더 세워 나눈다
      def fill_doors
        tidy_doors
        8.times do
          r = result
          break if r[:error]
          i = (r[:mods] || []).index { |m| m[:t].to_s == 'door' && m[:x1] - m[:x0] > 1000.0 }
          k = i ? mod_index(i) : nil
          break unless k
          list = LW.mods.map(&:dup)
          list.insert(k, { t: 'door', w: 0.0, n: 3, dn: 0 })
          break unless fits?(list)
          LW.save_mods(list)
        end
      rescue StandardError
        nil
      end

      # 폭이 정해진 통만 남으면 남는 자리를 문장으로 채운다 (마지막 통이 늘어나 버리지 않게)
      def ensure_auto
        list = LW.mods
        return if list.empty? || list.any? { |m| m[:w].to_f <= 0.0 }
        l2 = list.map(&:dup) + [{ t: 'door', w: 0.0, n: 3, dn: 0 }]
        LW.save_mods(l2) if fits?(l2)
      rescue StandardError
        nil
      end

      # 거실 쪽 수납장의 통 목록 (비어 있으면 지금 자동으로 나뉜 그대로를 목록으로 만든다)
      def rear_now
        l = LW.isl_opts[:rmods] || []
        return l.map(&:dup) unless l.empty?
        ((result[:rear] || {})[:mods] || []).map { |m| { t: m[:t].to_s, w: 0.0, n: 3, dn: 0 } }
      end

      def save_rear(list)
        Sketchup.write_default(DICT, 'isl_rmods', LW.rear_list(list).map { |m| { 't' => m[:t], 'w' => m[:w].round(1), 'n' => m[:n], 'dn' => m[:dn] } }.to_json.tr('"', "'"))
      end

      # 거실 쪽 수납장 통 바꾸기: 안 들어가면(오류 · 통이 300 보다 좁아짐) 되돌린다
      def try_rear(list)
        was = LW.isl_opts[:rmods] || []
        save_rear(list)
        r = begin
          result
        rescue StandardError
          nil
        end
        cs = r ? ((r[:rear] || {})[:cells] || []) : []
        ok = r && !r[:error] && cs.size == list.size && cs.all? { |m| m[:t].to_s == 'mang' || m[:x1] - m[:x0] >= 299.0 }
        return true if ok
        save_rear(was)
        @note = '거실 쪽 수납장에 자리가 모자랍니다. 다른 통을 먼저 빼 주세요.'
        false
      end

      def rear_cmd(s)
        list = rear_now
        case s
        when 'reset' then save_rear([])
        when /\Aadd:(door|drawer|mang)\z/
          c = { t: $1, w: ($1 == 'mang' ? 200.0 : 0.0), n: 3, dn: 0 }
          @sel >= 0 && @sel < list.size ? list.insert(@sel + 1, c) : list.push(c)
          try_rear(list)
        when /\Aadd:/ then @note = '거실 쪽 수납장에는 문장 · 서랍장 · 망장만 들어갑니다.'
        when /\Arm:(\d+)\z/
          k = $1.to_i
          if list.size > 1 && list[k] then list.delete_at(k); try_rear(list)
          else @note = '통은 하나는 있어야 합니다.'
          end
        when /\Amv:(\d+):(\d+)\z/                          # 통을 잡고 끌어서 자리 옮기기
          a = $1.to_i; b = $2.to_i
          if list[a] && list[b] && a != b
            c = list.delete_at(a)
            list.insert(b, c)
            try_rear(list)
          end
        end
        @sel = -1
      end

      def try_mods(list)
        was = LW.mods
        LW.save_mods(list)
        r = begin
          result
        rescue StandardError
          nil
        end
        return true unless r.nil? || r[:error]
        LW.save_mods(was)
        @note = r ? r[:error].to_s : '넣지 못했습니다.'
        false
      end

      def icmd(s)
        s = s.to_s
        @note = ''
        wd = lambda { |k, v| Sketchup.write_default(DICT, k, v) }
        il = LW.isl_opts
        case s
        when /\Aopen:(\d)\z/ then @open = $1.to_i
        when /\Afront:([snew])\z/ then turn($1)
        when /\Ause:(none|seat|store|mix)\z/
          u = $1
          if u == 'none' then wd.call('isl_seat', 'none')
          else
            wd.call('isl_seat', 'back')
            wd.call('isl_seat_d', 280.0) if u != 'seat' && il[:sd].to_f < 280.0          # 수납장이 들어가려면 거실 쪽 깊이가 280 은 되어야 한다
            if u == 'seat' then wd.call('isl_rw', -1)
            elsif u == 'store' then wd.call('isl_rw', 0)
            else
              f = ((result[:isl] || {})[:full] || plan[:w]).to_f
              wd.call('isl_rw', [300.0, [((f - 400.0) / 100.0).floor * 100.0, (f / 200.0).round * 100.0].min].max)
            end
          end
          refit
        when /\Asd:(-?1)\z/
          lo = use_of(il) == 'seat' ? 150.0 : 280.0
          wd.call('isl_seat_d', [[il[:sd].to_f + $1.to_i * 50.0, lo].max, [600.0, @box[:d] - 350.0].min].min)
          refit
        when 'rs' then wd.call('isl_rs', il[:rs].to_s == 'r' ? 'l' : 'r')
        when /\Arw:(-?1)\z/
          f = ((result[:isl] || {})[:full] || plan[:w]).to_f
          wd.call('isl_rw', [[il[:rw].to_f + $1.to_i * 100.0, 300.0].max, [f - 400.0, 300.0].max].min)
        when /\Att:(\d+)\z/ then (wd.call('isl_top_t', $1.to_f) if TOPS.include?($1.to_f)); refit
        when /\Aside:(wf|ep|none)\z/ then wd.call('isl_side', $1); refit
        when /\Aside:(epb|epf)\z/                          # EP 를 문 뒤에 / 문짝과 맞춤 (탭 줄의 버튼 대신 여기서 그림으로 고른다 — 하부장과 같다)
          wd.call('isl_side', 'ep'); wd.call('ep_side', $1 == 'epb' ? 'back' : 'front'); refit
        when /\Akick:([01])\z/ then wd.call('isl_nokick', $1 == '1' ? 0 : 1)
        when /\Arkick:([01])\z/ then wd.call('isl_rkick', $1.to_i)
        when /\Ahand:(\w+)\z/
          (@hand = $1; wd.call('isl_handle', @hand)) if HANDS.key?($1)
        when /\Arhand:(push|chan|knob|pull)\z/ then @rhand = $1; wd.call('isl_rhand', @rhand)
        when /\Ahleg:([fr])\z/ then @hleg = $1
        when /\Ashow:(sink|cook|dish|robo|hood)\z/ then @show = $1
        when /\Apick:hood:(.*)\z/m
          id = $1.to_s
          (@hood = id; wd.call('isl_hood', id)) if id == 'none' || IStep.hoods.any? { |q| q[:id] == id }
        when /\Acell:(n|dn|w):(auto|-?\d+)\z/
          ky = $1; v = $2
          rear = @leg == 'r' && %w[store mix].include?(use_of(il))
          list = rear ? rear_now : LW.mods.map(&:dup)
          k = rear ? @sel : mod_index(@sel)
          m = k && k >= 0 ? list[k] : nil
          if m
            case ky
            when 'n' then m[:n] = v.to_i == 2 ? 2 : 3
            when 'dn' then m[:dn] = [[v.to_i, 0].max, (m[:t].to_s == 'sink' ? 3 : 2)].min
            else
              if v == 'auto' then m[:w] = 0.0
              else
                cur = m[:w].to_f > 0.0 ? m[:w].to_f : begin
                  cs = rear ? ((result[:rear] || {})[:cells] || []) : (result[:mods] || [])
                  c = cs[@sel]
                  c ? ((c[:x1] - c[:x0]) / 50.0).round * 50.0 : 600.0
                end
                m[:w] = [[cur + v.to_i * 50.0, (m[:t].to_s == 'mang' ? 150.0 : 300.0)].max, 1200.0].min
              end
            end
            if rear then try_rear(list)
            elsif fits?(list) then LW.save_mods(list); ensure_auto
            else @note = '그 폭으로는 자리가 모자랍니다. 다른 통을 줄이거나 빼 주세요.'
            end
          end
        when /\Apick:(sink|faucet|cook|dish|robo):(.*)\z/m
          kd = $1; id = $2.to_s
          case kd
          when 'sink'
            if LW.sink_list.any? { |q| q[:id] == id }
              was = Sketchup.read_default(DICT, 'isl_sink', 'none').to_s
              wd.call('isl_sink', id)
              sw = defined?(DabinFurniture::LStep) && DabinFurniture::LStep.respond_to?(:sink_w) ? DabinFurniture::LStep.sink_w(id).to_f : 0.0
              list = LW.mods.map(&:dup)
              list.each { |m| m[:w] = sw + 100.0 if m[:t].to_s == 'sink' && sw > 100.0 }      # 싱크볼 통 폭 = 볼 폭 + 100
              if fits?(list) then LW.save_mods(list); fill_doors
              else wd.call('isl_sink', was); @note = '이 싱크볼은 자리가 모자라 넣지 못했습니다. 다른 통을 먼저 빼 주세요.'
              end
            end
          when 'faucet' then wd.call('isl_faucet', id) if id == 'none' || LW.faucets.include?(id)
          when 'cook' then (@cookid = id; wd.call('isl_cookid', id)) if defined?(::DabinAppliance::Cook) && ::DabinAppliance::Cook.find(id)
          when 'dish' then (@dishid = id; wd.call('isl_dishid', id)) if defined?(::DabinAppliance::Dish) && ::DabinAppliance::Dish::LIST.any? { |f| f[:id] == id }
          when 'robo' then wd.call('isl_robo', id) if id == 'none' || (defined?(::DabinAppliance::Robo) && ::DabinAppliance::Robo::LIST.any? { |f| f[:id] == id })
          end
        when /\Asel:(-?\d+)\z/
          @sel = $1.to_i
          if @leg != 'r' && @sel >= 0 && (m = (result[:mods] || [])[@sel]) && %w[sink cook dish robo].include?(m[:t].to_s) then @show = m[:t].to_s end      # 누른 통의 제품 고르기를 펼친다
        when /\Aleg:([fr])\z/ then @leg = $1; @sel = -1
        when ->(x) { @leg == 'r' && %w[store mix].include?(use_of(il)) && (x == 'reset' || x.start_with?('add:', 'rm:', 'mv:')) } then rear_cmd(s)
        when 'reset'
          LW.save_mods([]); @sel = -1; refit
        when /\Aadd:(\w+)\z/
          t = $1
          return unless ADD.key?(t)
          @show = t if %w[sink cook dish robo].include?(t)
          list = LW.mods.map(&:dup)
          if ONE.include?(t) && list.any? { |m| m[:t].to_s == t }
            list.reject! { |m| m[:t].to_s == t }
            list = LW.auto_mods(plan[:w]) if list.empty?
            try_mods(list)
            fill_doors
          else
            fw = { 'cook' => 600.0, 'dish' => 600.0, 'robo' => 600.0, 'rice' => 600.0, 'mang' => 200.0 }[t] || 0.0
            if t == 'sink'                                         # 싱크볼: 소스 보관함의 싱크볼을 쓴다 (고른 것이 없으면 첫 번째 것). 통 폭 = 볼 폭 + 100
              sid = Sketchup.read_default(DICT, 'isl_sink', 'none').to_s
              sl = LW.sink_list
              sid = (sl.first || {})[:id].to_s unless sl.any? { |q| q[:id] == sid }
              if sid.empty?
                @note = '소스 보관함의 싱크볼 탭에 싱크볼이 없습니다. 싱크볼 소스를 먼저 넣어 주세요.'
                changed
                return
              end
              wd.call('isl_sink', sid)
              sw = defined?(DabinFurniture::LStep) && DabinFurniture::LStep.respond_to?(:sink_w) ? DabinFurniture::LStep.sink_w(sid).to_f : 0.0
              fw = sw > 100.0 ? sw + 100.0 : 900.0
            end
            c = { t: t, w: fw, n: 3, dn: 0 }
            at = @sel >= 0 ? mod_index(@sel) : nil
            l2 = list.map(&:dup); at ? l2.insert(at + 1, c) : l2.push(c)
            ok = fits?(l2)
            while !ok && t != 'door'                               # 자리가 모자라면 문장을 오른쪽부터 하나씩 빼서 자리를 낸다 (문장을 넣을 때는 빼지 않는다)
              k = l2.rindex { |m| !m.equal?(c) && m[:t].to_s == 'door' && m[:w].to_f <= 0.0 }
              break unless k
              l2.delete_at(k)
              ok = fits?(l2)
            end
            if ok then LW.save_mods(l2)
            else @note = '자리가 모자랍니다. 다른 통을 먼저 빼 주세요.'
            end
          end
          ensure_auto
          fill_doors
          @sel = -1
        when /\Arm:(\d+)\z/
          k = mod_index($1.to_i)
          list = LW.mods.map(&:dup)
          if k && list.size > 1 then list.delete_at(k); try_mods(list); fill_doors
          elsif k then @note = '통은 하나는 있어야 합니다.'
          end
          ensure_auto
          @sel = -1
        when /\Amv:(\d+):(\d+)\z/                          # 통을 잡고 끌어서 자리 옮기기 (하부장과 같다)
          ka = mod_index($1.to_i); kb = mod_index($2.to_i)
          list = LW.mods.map(&:dup)
          if ka && kb && ka != kb
            c = list.delete_at(ka)
            list.insert(kb, c)
            try_mods(list)
          elsif ka.nil? || kb.nil?
            @note = '그 통은 옮길 수 없습니다.'
          end
          @sel = -1
        else return
        end
        changed
      rescue StandardError => e
        DabinFurniture.log("아일랜드 단계 오류 (#{s}): #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      end
    end

    module Panel
      KEY = 'DabinFurnitureIStep'.freeze unless defined?(KEY)

      def self.drop(tool); @tool = nil if @tool.equal?(tool); end

      def self.push(t)
        return unless @dlg && @dlg.visible? && @tool.equal?(t) && DabinFurniture::Hub.owner == KEY
        @dlg.execute_script("setS(#{t.istate.to_json})")
      rescue StandardError => e
        DabinFurniture.log("아일랜드 단계: 화면 보내기 오류: #{e.class}: #{e.message}")
      end

      def self.html(t)
        HTML.sub('<!--TABS-->') { DabinFurniture::Hub.tabs_html('island') }.sub('/*STATE*/') { "setS(#{t.istate.to_json});" }
      end

      def self.show(t)
        @tool = t
        d = DabinFurniture::Hub.dialog(dialog_title: '가구 - 아일랜드', preferences_key: KEY, width: 760, height: 860, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        @dlg = d
        live = lambda { x = @tool; x.is_a?(Tool) && !x.done? ? x : nil }
        d.add_action_callback('step') { |_c, s| (x = live.call) && x.icmd(s) }
        d.add_action_callback('jslog') { |_c, m| DabinFurniture.log("아일랜드 단계 창: #{m.to_s[0, 300]}") }
        d.add_action_callback('tab') { |_c, tb| DabinFurniture::Hub.switch(tb) }
        d.add_action_callback('space') { |_c| DabinFurniture::Hub.space }
        d.add_action_callback('apply') { |_c| (x = live.call) && x.commit }
        d.add_action_callback('cancel') { |_c| (x = @tool) && x.cancel }
        d.set_html(html(t))
        d.set_on_closed { x = @tool; x.closed if x }
        DabinFurniture::Hub.present(d)
      rescue StandardError => e
        DabinFurniture.log("아일랜드 단계 설정창 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      end

      remove_const(:HTML) if const_defined?(:HTML)
      HTML = <<-'HTML'
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
html,body{overflow-y:auto}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;font-size:13px}
.head{padding:10px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.head span{font-size:12px;font-weight:normal;color:#7a8494;margin-left:8px}
.chips{display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.chips button{border:1px solid #cfd6e0;background:#fff;border-radius:16px;padding:6px 12px;font-family:inherit;font-size:13px;cursor:pointer}
.chips button.on{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.line{display:flex;align-items:center;gap:8px;margin-bottom:8px}.line:last-child{margin-bottom:0}
.line>b{font-weight:normal;color:#4a5564;white-space:nowrap}
.num{min-width:44px;text-align:center;font-weight:bold;font-size:15px}
.step{border:1px solid #d6dae0;border-radius:10px;padding:8px 10px;margin:6px 8px;background:#fff}
.sth{font-weight:bold;font-size:14px;cursor:pointer}.sth i{display:inline-block;width:22px;height:22px;line-height:22px;border-radius:11px;background:#1f64d6;color:#fff;text-align:center;font-style:normal;margin-right:8px}
.step.open .sth{margin-bottom:8px}.step:not(.open){background:#f6f8fb}.step:not(.open) .sth i{background:#9aa6b8}.step:not(.open) .bd{display:none}
.sum{font-weight:normal;color:#1857c2;font-size:12.5px;margin-left:10px}.tip{font-size:12px;color:#5d6877;margin-bottom:6px;line-height:1.5}
.nx{margin-left:auto;border:1px solid #1f64d6;background:#fff;color:#1f64d6;border-radius:16px;padding:6px 14px;font-family:inherit;font-size:13px;font-weight:bold;cursor:pointer}
.cards{display:flex;gap:8px;flex-wrap:wrap}.card{border:1px solid #d6dae0;border-radius:8px;padding:6px 8px;cursor:pointer;background:#fafafa;width:158px;text-align:center}
.card.on{border:2px solid #e07832;background:#fff7f0}.card b{display:block;font-size:12.5px;margin-top:4px}.card span{font-size:11px;color:#5d6877;line-height:1.5;display:block}
#hint{margin:6px 10px;font-size:12.5px;color:#d03a2e;font-weight:bold;min-height:16px}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:4px 12px 12px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
.hubpick .rndside{display:none}.hubtabs .epside{display:none}
svg text{font-family:'Malgun Gothic','Segoe UI',sans-serif}
</style></head><body>
<!--TABS-->
<div class="head">아일랜드<span id="size"></span></div>
<div class="step" id="st1"><div class="sth" onclick="go(1)"><i>1</i>방향 · 거실 쪽 쓰임<span class="sum" id="s1"></span></div><div class="bd">
  <div class="tip">위에서 본 모습 — 실제 박스와 같은 방향입니다. <b>문이 달릴 쪽(주방 쪽)의 변을 그림에서 누르세요.</b></div>
  <div id="top1"></div>
  <div class="tip" style="margin-top:8px">거실 쪽은 어떻게 쓸까요? (옆에서 본 모습 — 왼쪽이 거실 · 오른쪽이 주방)</div>
  <div class="cards" id="use"></div>
  <div class="line" id="sdrow" style="margin-top:8px"></div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(2)">다음 ▼</button></div></div></div>
<div class="step" id="st2"><div class="sth" onclick="go(2)"><i>2</i>상판 두께<span class="sum" id="s2"></span></div><div class="bd">
  <div class="tip">옆에서 본 모습 — ① 에서 고른 그대로입니다 (왼쪽이 거실 쪽 · 오른쪽이 주방 쪽). 주황색이 상판입니다.</div>
  <div id="tpic"></div>
  <div class="line" style="margin-top:8px"><b>상판 두께</b><div class="chips" id="tt"></div><button class="nx" onclick="go(3)">다음 ▼</button></div></div></div>
<div class="step" id="st3"><div class="sth" onclick="go(3)"><i>3</i>양쪽 마감<span class="sum" id="s3"></span></div><div class="bd">
  <div class="tip">앞(주방 쪽)에서 본 왼쪽 끝</div><div class="cards" id="fin"></div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(4)">다음 ▼</button></div></div></div>
<div class="step" id="st4"><div class="sth" onclick="go(4)"><i>4</i>걸레받이<span class="sum" id="s4"></span></div><div class="bd">
  <div class="tip">옆에서 본 모습 — ① 에서 고른 그대로입니다 (왼쪽이 거실 쪽 · 오른쪽이 주방 쪽 장). 주황색이 걸레받이 자리입니다.</div>
  <div id="kpic"></div><div class="line" id="kick" style="margin-top:8px"></div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(5)">다음 ▼</button></div></div></div>
<div class="step" id="st5"><div class="sth" onclick="go(5)"><i>5</i>손잡이<span class="sum" id="s5"></span></div><div class="bd">
  <div class="line" id="hlegrow"><b>고를 장</b><div class="chips" id="hlegs"></div><span class="tip" style="margin:0">먼저 장을 고르고 (그림을 눌러도 됩니다) → 아래 카드에서 그 장의 손잡이를 고릅니다</span></div>
  <div class="tip">옆에서 본 윗부분 — ① 에서 고른 그대로입니다 (왼쪽이 거실 쪽 · 오른쪽이 주방 쪽). 파란 테두리가 지금 고르는 장입니다.</div>
  <div id="hpic"></div>
  <div class="tip" id="htip" style="margin-top:8px"></div><div class="cards" id="hand"></div>
  <div class="line" style="margin-top:6px"><button class="nx" onclick="go(6)">다음 ▼</button></div></div></div>
<div class="step" id="st6"><div class="sth" onclick="go(6)"><i>6</i>통 선택 · 나누기<span class="sum" id="s6"></span></div><div class="bd">
  <div class="line" id="legrow"><b>만질 장</b><div class="chips" id="legs6"></div><span class="tip" style="margin:0">거실 쪽에도 수납장이 있어서 따로 고릅니다</span></div>
  <div class="tip">통을 누르고 Delete 를 누르면 빠집니다. 통을 눌러 둔 채 아래에서 고르면 그 오른쪽에 들어갑니다.</div>
  <div id="pic6"></div>
  <div class="line" id="cellopt" style="margin-top:8px;background:#f3f6fb;border:1px solid #d5dbe4;border-radius:8px;padding:8px 10px"></div>
  <div class="line" style="margin-top:8px"><div class="chips" id="add"></div></div>
  <div class="tip">싱크볼 · 인덕션 · 식세기 · 밥솥장 · 로청장은 한 번 더 누르면 빠집니다</div>
  <div id="opt6"></div></div></div>
<div id="hint"></div>
<div class="foot"><button onclick="sketchup.cancel()">취소</button><button class="ok" onclick="sketchup.apply()">만들기</button></div>
<script>
var ST=null,DR6=-1,DX6=0,CX6=[];
var C={kit:'#2466d9',kitf:'#b0ccf4',seat:'#f0a04b',sto:'#8f6fd6',stof:'#ddd0f6',wall:'#a3a8b0',top:'#e1dfd8',ln:'#5d6877'};
var NM={none:'막기',seat:'의자 자리',store:'수납',mix:'의자 + 수납'},DS={none:'거실 쪽을 판으로 마감',seat:'상판이 나오고 아래가 비어<br>바 의자가 들어감',store:'거실 쪽에도 문을 달아<br>얕은 수납장으로 씀',mix:'한쪽은 의자 자리<br>한쪽은 수납장'};
var FN={wf:['상판 내림','상판이 옆으로 바닥까지 내려옴'],epb:['EP · 문 뒤','문이 EP 앞날을 덮음'],epf:['EP · 문짝과 맞춤','EP 가 앞에서 보임'],none:['없음','통 옆판이 그대로 보임']};
function el(i){return document.getElementById(i);}
function cmd(s){try{sketchup.step(s);}catch(e){}}
function go(n){cmd('open:'+n);}
function hz(){return ST.front=='s'||ST.front=='n';}
function len(){return hz()?ST.W:ST.D;} function dep(){return hz()?ST.D:ST.W;}
function rd(){return ST.use=='none'?0:Math.min(ST.sd,dep()-350);}
function chip(on,t,js){return '<button class="'+(on?'on':'')+'" onclick="'+js+'">'+t+'</button>';}
// 의자 (옆모습). (x, by) = 바닥의 가운데, k = 배율
function stool(x,by,k){var sh=650*k,o='';
  o+='<path d="M'+(x-150*k)+','+by+' L'+(x-95*k)+','+(by-sh+18*k)+' M'+(x+150*k)+','+by+' L'+(x+95*k)+','+(by-sh+18*k)+'" stroke="#6a6f77" stroke-width="'+Math.max(1.2,14*k)+'" stroke-linecap="round" fill="none"/>';
  o+='<line x1="'+(x-128*k)+'" y1="'+(by-230*k)+'" x2="'+(x+128*k)+'" y2="'+(by-230*k)+'" stroke="#6a6f77" stroke-width="'+Math.max(1,10*k)+'" stroke-linecap="round"/>';
  o+='<rect x="'+(x-180*k)+'" y="'+(by-sh-22*k)+'" width="'+(360*k)+'" height="'+(44*k)+'" rx="'+(22*k)+'" fill="#f4efe6" stroke="#6a6f77" stroke-width="1"/>';
  return o;}
// 옆에서 본 모습. 왼쪽이 거실 · 오른쪽이 주방
function side(u,ox,oy,k,lab){var D=dep(),H=ST.H,r=(u=='none'?0:Math.min(Math.max(ST.sd,u=='seat'?150:280),D-350)),tt=Math.max(ST.tt,30),o='',by=oy+H*k,X=function(d){return ox+d*k;},Z=function(z){return by-z*k;};
  var R=function(d0,d1,z0,z1,f,st){return '<rect x="'+X(d0).toFixed(1)+'" y="'+Z(z1).toFixed(1)+'" width="'+Math.max((d1-d0)*k,0.8).toFixed(1)+'" height="'+Math.max((z1-z0)*k,0.8).toFixed(1)+'" fill="'+f+'" stroke="'+(st||C.ln)+'" stroke-width="0.9"/>';};
  o+='<line x1="'+(ox-70*k-8)+'" y1="'+by+'" x2="'+(X(D)+70*k+8)+'" y2="'+by+'" stroke="#9aa3b0" stroke-width="1.2"/>';
  o+=R(r,D-20,100,H-tt,'#fbfbf9')+R(r+60,D-20,0,100,'#dcd9d0')+R(D-20,D,100,H-tt-30,C.kitf,C.kit);
  if(u=='none')o+=R(0,18,0,H-tt,'#c9ccd2','#7d838c');
  if(u=='store'||(u=='mix'&&lab!='seat'))o+=R(20,r,100,H-tt,'#fbfbf9')+R(20,r-60,0,100,'#dcd9d0')+R(0,20,100,H-tt-30,C.stof,C.sto);
  if(u=='seat'||(u=='mix'&&lab=='seat')){o+=R(r-18,r,0,H-tt,'#c9ccd2','#7d838c')+stool(X(r*0.42),by,k);}
  o+=R(0,D,H-tt,H,C.top);
  return o;}
// 위에서 본 모습의 네모: u = 앞 변을 따라(문 쪽에서 볼 때 왼쪽→오른쪽), v = 거실 쪽(0) → 주방 쪽(깊이)
function M(u0,u1,v0,v1){var W=ST.W,D=ST.D,f=ST.front;
  if(f=='s')return [u0,v0,u1,v1]; if(f=='n')return [W-u1,D-v1,W-u0,D-v0];
  if(f=='e')return [v0,D-u1,v1,D-u0]; return [W-v1,u0,W-v0,u1];}
function topv(ox,oy,k){var o='',L=len(),dp=dep(),r=rd(),u=ST.use;
  var Q=function(q,f,st,ex){return '<rect x="'+(ox+q[0]*k).toFixed(1)+'" y="'+(oy+q[1]*k).toFixed(1)+'" width="'+((q[2]-q[0])*k).toFixed(1)+'" height="'+((q[3]-q[1])*k).toFixed(1)+'" fill="'+f+'" stroke="'+(st||'none')+'" '+(ex||'')+' style="pointer-events:none"/>';};
  var T=function(q,t,c,sz){return '<text x="'+(ox+(q[0]+q[2])/2*k).toFixed(1)+'" y="'+(oy+(q[1]+q[3])/2*k+4).toFixed(1)+'" font-size="'+(sz||12)+'" font-weight="bold" fill="'+c+'" text-anchor="middle" style="pointer-events:none">'+t+'</text>';};
  o+=Q(M(0,L,r,dp),C.kit,'#1a4fb0','fill-opacity="0.85"');
  var sa=0,sb=L,ta=0,tb=0;
  if(u=='store'){sa=sb=0;ta=0;tb=L;} else if(u=='mix'){var rw=Math.min(Math.max(ST.rw,300),L-400);if(ST.lay){ta=ST.lay.g0;tb=ST.lay.g1;sa=ST.lay.s0;sb=ST.lay.s1;}else{sa=0;sb=rw;ta=rw;tb=L;}}
  if(u=='none')o+=Q(M(0,L,0,26),C.wall,'#7d838c');
  if((u=='seat'||u=='mix')&&sb>sa){o+=Q(M(sa,sb,0,r),C.seat,'#c9772a','fill-opacity="0.8"')+T(M(sa,sb,0,r),'의자 자리','#7a4310',11.5);}
  if((u=='store'||u=='mix')&&tb>ta){o+=Q(M(ta,tb,0,r),C.sto,'#6b4fb4','fill-opacity="0.8"')+T(M(ta,tb,0,r),'거실 쪽 수납','#fff',11.5);}
  o+=T(M(0,L,r,dp),'주방 쪽 장 (문)','#fff',13);
  o+=Q(M(0,L,dp-14,dp),'#0f3f9a','none');
  return o;}
function drawTop(){var k=Math.min(420/ST.W,230/ST.D),w=ST.W*k,h=ST.D*k,ox=(680-w)/2,oy=36,PH=oy+h+36,o='<svg width="680" height="'+PH+'"><rect width="680" height="'+PH+'" rx="8" fill="#eceef2"/>';
  o+=topv(ox,oy,k);
  // 네 변의 버튼: 켜진 변 = 주방 쪽(문). 나머지는 '누르면 이쪽이 주방 쪽' 이라고 적어 둔다 (무엇인지 모를 빈 막대가 되지 않게)
  var B=20,E={n:[ox,oy-B-2,w,B],s:[ox,oy+h+2,w,B],w:[ox-B-2,oy,B,h],e:[ox+w+2,oy,B,h]},OP={s:'n',n:'s',e:'w',w:'e'};
  ['n','s','e','w'].forEach(function(d){var q=E[d],on=ST.front==d,vt=(d=='e'||d=='w'),cx=q[0]+q[2]/2,cy=q[1]+q[3]/2;
    o+='<rect x="'+q[0].toFixed(1)+'" y="'+q[1].toFixed(1)+'" width="'+q[2].toFixed(1)+'" height="'+q[3].toFixed(1)+'" rx="6" fill="'+(on?'#1f64d6':'#fff')+'" stroke="'+(on?'#1f64d6':'#9fb3d1')+'" stroke-dasharray="'+(on?'':'4 3')+'" style="cursor:pointer" onclick="cmd(\'front:'+d+'\')"/>';
    var t=on?'주방 쪽 (문)':(OP[ST.front]==d?'거실 쪽 · 누르면 이쪽이 주방 쪽':'누르면 이쪽이 주방 쪽');
    if(vt&&q[3]<150)t=on?'주방 쪽':'누르기';
    o+='<text x="'+cx.toFixed(1)+'" y="'+(cy+4).toFixed(1)+'" font-size="11.5" font-weight="bold" fill="'+(on?'#fff':'#4a6fa8')+'" text-anchor="middle" '+(vt?'transform="rotate('+(d=='w'?-90:90)+' '+cx.toFixed(1)+' '+cy.toFixed(1)+')"':'')+' style="pointer-events:none">'+t+'</text>';});
  o+='</svg>';el('top1').innerHTML=o;}
// 앞에서 본 왼쪽 끝 (양쪽 마감 카드)
function finpic(f){
  if(f=='epb'||f=='epf'){          // 위에서 본 끝 모습 (아래쪽이 문): 문 뒤 = 문이 EP 앞날을 덮는다 · 문짝과 맞춤 = EP 가 문 면까지 나온다
    var q='<svg viewBox="0 0 150 96" width="150" height="96"><rect x="46" y="14" width="96" height="52" fill="#fbfbf9" stroke="#5d6877"/>';
    q+='<rect x="34" y="14" width="12" height="'+(f=='epb'?52:64)+'" fill="#c9ccd2" stroke="#5d6877"/>';
    q+='<rect x="'+(f=='epb'?34:48)+'" y="68" width="'+(f=='epb'?108:94)+'" height="10" fill="#1f64d6" fill-opacity="0.25" stroke="#1f64d6"/>';
    q+='<text x="90" y="92" font-size="10" fill="#1f64d6" text-anchor="middle">문</text><text x="40" y="10" font-size="10" fill="#4a5564" text-anchor="middle">EP</text></svg>';return q;}
  var o='<svg viewBox="0 0 150 96" width="150" height="96"><line x1="10" y1="88" x2="140" y2="88" stroke="#9aa3b0" stroke-width="1.2"/>';
  var x=f=='none'?40:46;
  o+='<rect x="'+x+'" y="20" width="94" height="58" fill="#fbfbf9" stroke="#5d6877"/><rect x="'+(x+6)+'" y="78" width="88" height="10" fill="#dcd9d0" stroke="#5d6877"/>';
  if(f=='ep')o+='<rect x="40" y="20" width="6" height="68" fill="#c9ccd2" stroke="#5d6877"/>';
  if(f=='wf')o+='<rect x="40" y="13" width="7" height="75" fill="#e1dfd8" stroke="#5d6877"/>';
  o+='<rect x="40" y="13" width="100" height="7" fill="#e1dfd8" stroke="#5d6877"/></svg>';return o;}
var BG0='<rect x="0" y="0" width="200" height="HH" rx="8" fill="#eff1f4"/>',BLU='#1f64d6';
// ④ 걸레받이 카드 그림 (하부장과 같은 그림 · 아일랜드는 뒤에 벽이 없다)
function kv(on){var o='<svg viewBox="0 0 200 190" style="width:100%;height:auto;display:block">'+BG0.replace('HH',190)+'<rect x="20" y="176" width="160" height="4" fill="#777"/>';
  o+='<rect x="48" y="24" width="128" height="8" fill="#fbfbf8" stroke="#9aa0a8"/><rect x="60" y="32" width="110" height="'+(on?118:138)+'" fill="#fbfbf8" stroke="#9aa0a8"/><text x="112" y="84" text-anchor="middle" font-size="11" font-weight="bold" fill="#7a8494">아일랜드</text>';
  o+='<rect x="54" y="40" width="5" height="'+(on?110:132)+'" fill="#fff" stroke="'+BLU+'" stroke-width="1.4"/>';
  if(on)o+='<rect x="76" y="150" width="94" height="26" fill="#f8c9a0" stroke="#e07832" stroke-width="1.4"/><text x="112" y="142" text-anchor="middle" font-size="10.5" font-weight="bold" fill="#b85a18">↓ 걸레받이 100</text>';
  else o+='<rect x="60" y="170" width="110" height="6" fill="#f8c9a0" stroke="#e07832" stroke-width="1.4"/><text x="108" y="162" text-anchor="middle" font-size="10.5" font-weight="bold" fill="#b85a18">↓ 좌대 (앞선)</text>';
  return o+'</svg>';}
// ⑤ 손잡이 카드 그림 (하부장과 같은 그림)
function hv(k){var SW='fill="#c8ad84" stroke="#7a5f3a"',PN='fill="#f5f3ee" stroke="#7a8494" stroke-width="1.3"',DR='fill="#e7f0fb" stroke="'+BLU+'" stroke-width="1.5"';
  var o='<svg viewBox="0 0 200 250" style="width:100%;height:auto;display:block">'+BG0.replace('HH',250)+'<line x1="60" y1="8" x2="60" y2="34" stroke="#9aa0a8"/><rect x="60" y="18" width="116" height="16" fill="#fde3c8" stroke="#e07832" stroke-width="1.4"/><text x="118" y="30" text-anchor="middle" font-size="10" font-weight="bold" fill="#b85a18">상판</text>';
  var fing=function(pts){return '<polyline points="'+pts+'" fill="none" stroke="#c0392b" stroke-width="4" stroke-linejoin="round" stroke-linecap="round"/><line x1="34" y1="36" x2="34" y2="64" stroke="#333"/><text x="22" y="54" text-anchor="middle" font-size="10" font-weight="bold" fill="#333">30</text>';};
  if(k=='chan'){o+='<polygon points="82,92 176,92 176,36 120,36 120,92" '+PN+'/><rect x="82" y="92" width="94" height="148" '+PN+'/><polygon points="82,84 112,84 112,36 120,36 120,92 82,92" fill="#dcc9a8" stroke="#7a5f3a"/>';
    o+='<rect x="122" y="36" width="20" height="10" '+SW+'/><rect x="144" y="36" width="30" height="10" '+SW+'/><rect x="62" y="60" width="18" height="180" '+DR+'/>'+fing('38,48 92,50 96,74');
    o+='<text x="148" y="68" text-anchor="middle" font-size="9" font-weight="bold" fill="#7a5f3a">목찬넬 (ㄴ자)</text>';}
  else if(k=='bevel'){o+='<rect x="98" y="36" width="78" height="204" '+PN+'/><rect x="82" y="80" width="16" height="160" '+PN+'/><rect x="82" y="36" width="16" height="44" fill="#cfe0f5" stroke="'+BLU+'" stroke-width="1.4"/>';
    o+='<rect x="100" y="36" width="30" height="10" '+SW+'/><rect x="144" y="36" width="30" height="10" '+SW+'/><polygon points="62,60 68,60 80,80 80,240 62,240" '+DR+'/>'+fing('38,48 64,50 76,64');
    o+='<text x="140" y="62" text-anchor="middle" font-size="8.5" font-weight="bold" fill="'+BLU+'">서라운딩 (틈 뒤 막음)</text>';}
  else{o+='<rect x="82" y="36" width="94" height="204" '+PN+'/><rect x="84" y="36" width="30" height="10" '+SW+'/><rect x="144" y="36" width="30" height="10" '+SW+'/><rect x="62" y="40" width="18" height="200" '+DR+'/>';
    if(k=='push')o+='<circle cx="86" cy="52" r="4" fill="#59616c"/><rect x="80" y="50" width="6" height="4" fill="#59616c"/><path d="M40 120 h18 m-6 -5 l6 5 l-6 5" fill="none" stroke="#1f64d6" stroke-width="1.6"/><text x="38" y="112" text-anchor="middle" font-size="8.5" font-weight="bold" fill="#1f64d6">누름</text><text x="120" y="66" text-anchor="middle" font-size="8.5" font-weight="bold" fill="#59616c">푸시 장치</text>';
    else if(k=='knob')o+='<rect x="50" y="86" width="12" height="8" fill="#fff" stroke="#7a8494"/><rect x="42" y="76" width="9" height="28" rx="4" fill="#fff" stroke="#7a8494"/>';
    else o+='<rect x="38" y="84" width="24" height="10" rx="5" fill="#fff" stroke="#7a8494"/>';}
  o+='<text x="130" y="150" text-anchor="middle" font-size="9" fill="#7a8494">통 옆판</text><text x="130" y="163" text-anchor="middle" font-size="9" fill="#7a8494">(상판까지 올라감)</text>';
  return o+'</svg>';}
var COL={door:'#1f64d6',drawer:'#3c6eaa',sink:'#1f6fd6',cook:'#c98a00',dish:'#2e9950',robo:'#7a55c7',mang:'#467882',rice:'#965a3c'};
function drawCells(){var RV=(ST.leg=='r'&&ST.rcells&&ST.rcells.length>0),CL=RV?ST.rcells:ST.cells,tot=0;CL.forEach(function(m){tot+=m.w;});
  // 하부장 ⑥ 과 같은 색 · 같은 방식: 통(옆판 · 선반)은 실선, 문은 파란 점선, 빨간 점선이 모이는 쪽이 경첩. 위에는 상판을 위에서 본 모습
  var ftot=0;ST.cells.forEach(function(m){ftot+=m.w;});
  var HT=ST.H,k=Math.min(590/(Math.max(ftot,tot)||1),0.3),x0=(680-tot*k)/2,xt=(680-ftot*k)/2,dp=Math.min(dep(),1200),rr=rd(),ty=14,by=Math.round(ty+dp*k+26+HT*k),PH=by+44,o='';
  var tt=ST.tt||12,kh=RV?(ST.rkick?100:0):(ST.kick?100:0),zt=HT-tt,zd=RV?zt-(ST.reh=='chan'?30:3):zt-((ST.hand=='chan'||ST.hand=='bevel')?30:3),T=18;
  function X(a){return x0+a*k;} function Z(z){return by-z*k;}
  function R(a,b,z0,z1,fill,st,sw,ex){return '<rect x="'+X(a).toFixed(1)+'" y="'+Z(z1).toFixed(1)+'" width="'+Math.max((b-a)*k,0.6).toFixed(1)+'" height="'+Math.max((z1-z0)*k,0.6).toFixed(1)+'" fill="'+fill+'" stroke="'+(st||'none')+'" stroke-width="'+(sw||0.7)+'" '+(ex||'style="pointer-events:none"')+'/>';}
  function TXT(a,z,t,sz,c,dy){return '<text x="'+X(a).toFixed(1)+'" y="'+(Z(z)+(dy||4)).toFixed(1)+'" font-size="'+(sz||10.5)+'" font-weight="bold" fill="'+(c||'#3a3f47')+'" text-anchor="middle" style="pointer-events:none">'+t+'</text>';}
  function DOOR(a,b,z0,z1){return R(a+1.5,b-1.5,z0,z1,'#1f64d6','#1f64d6',1,'fill-opacity="0.05" stroke-dasharray="5 4" style="pointer-events:none"');}
  function SW(a,b,z0,z1,hl){var hx=hl?a:b,ox=hl?b:a;return '<polyline points="'+X(ox).toFixed(1)+','+Z(z1).toFixed(1)+' '+X(hx).toFixed(1)+','+Z((z0+z1)/2).toFixed(1)+' '+X(ox).toFixed(1)+','+Z(z0).toFixed(1)+'" fill="none" stroke="#d7462a" stroke-width="1.1" stroke-dasharray="5 4" style="pointer-events:none"/>';}
  o+='<rect x="0" y="0" width="680" height="'+PH+'" rx="8" fill="#eceef2" onclick="cmd(\'sel:-1\')"/>';
  // 위에서 본 상판 (위쪽이 거실 · 아래쪽이 문)
  var fy=ty+dp*k;
  // 위에서 본 상판: 주방 쪽 장 · 의자 자리 · 거실 쪽 수납을 나눠 보여 주고, 누르면 그 장을 만진다 (만지는 쪽은 파란 테두리)
  var XT=function(v){return xt+v*k;},xa0=ST.xa||0,sto=(ST.use=='store'||ST.use=='mix');
  var zone=function(u0,u1,y0,y1,f,op,t,tc,js,on){var q='<rect x="'+XT(u0).toFixed(1)+'" y="'+(ty+y0*k).toFixed(1)+'" width="'+((u1-u0)*k).toFixed(1)+'" height="'+((y1-y0)*k).toFixed(1)+'" fill="'+f+'" fill-opacity="'+op+'" stroke="'+(on?'#1f64d6':'#5d6877')+'" stroke-width="'+(on?2.4:0.8)+'" '+(js?'style="cursor:pointer" onclick="'+js+'"':'')+'/>';
    if(t)q+='<text x="'+XT((u0+u1)/2).toFixed(1)+'" y="'+(ty+(y0+y1)/2*k+4).toFixed(1)+'" font-size="10.5" font-weight="bold" fill="'+tc+'" text-anchor="middle" style="pointer-events:none">'+t+'</text>';return q;};
  o+=zone(0,ftot,rr,dp,'#e1dfd8',1,(RV?'주방 쪽 장 — 누르면 이 장을 만집니다':''),'#4a5564',(sto?"cmd('leg:f')":''),sto&&!RV);
  if(rr>0){var sa=0,sb=ftot,ga=0,gb=0;
    if(ST.use=='store'){sa=sb=0;ga=0;gb=ftot;}
    else if(ST.use=='mix'&&ST.lay){sa=Math.max(ST.lay.s0-xa0,0);sb=Math.min(ST.lay.s1-xa0,ftot);ga=Math.max(ST.lay.g0-xa0,0);gb=Math.min(ST.lay.g1-xa0,ftot);}
    if(sb>sa)o+=zone(sa,sb,0,rr,'#f0a04b',0.45,'의자 자리','#7a4310','',false);
    if(gb>ga)o+=zone(ga,gb,0,rr,'#8f6fd6',RV?0.6:0.4,'거실 쪽 수납장'+(RV?'':' — 누르면 이 장을 만집니다'),'#4b3590',"cmd('leg:r')",RV);}
  o+='<text x="340" y="'+(fy+15).toFixed(1)+'" font-size="10.5" '+(RV?'font-weight="bold" fill="#6b4fb4"':'fill="#7a8494"')+' text-anchor="middle">▲ 위에서 본 상판 (아래쪽이 주방 쪽 문)　·　▼ '+(RV?'거실 쪽에서 본 수납장':'주방 쪽에서 본 모습')+'</text>';
  var a=0,nf=0,lab=[];
  CL.forEach(function(m,i){var b=a+m.w,c=(a+b)/2,last=i==CL.length-1,fr=m.fr||[];
    var doors=fr.filter(function(q){return q[4]=='d';}),draws=fr.filter(function(q){return q[4]!='d';});
    if(m.t!='dish'&&m.t!='robo'){o+=R(a,b,kh,zt,'#fbfbf9','#5d6877',0.8);o+=R(a,a+T,kh,zt,'#e9e7e1','#5d6877',0.6)+R(b-T,b,kh,zt,'#e9e7e1','#5d6877',0.6)+R(a+T,b-T,kh,kh+T,'#e9e7e1','#5d6877',0.6);}
    // 문 · 서랍 앞판: 실제로 만들어지는 자리 그대로
    var fronts=function(){var s='';draws.forEach(function(q){s+=DOOR(a+q[0],a+q[1],q[2],q[3]-3);});
      doors.forEach(function(q,j){var n=doors.length,hl=n==1?!last:(j<n/2);s+=DOOR(a+q[0],a+q[1],q[2],q[3])+SW(a+q[0],a+q[1],q[2],q[3],hl);});return s;};
    if(m.t=='drawer'){o+=fronts()+TXT(c,(kh+zd)/2,'서랍 '+(draws.length||3)+'단');lab.push('서랍장 · '+Math.round(m.w));}
    else if(m.t=='door'){nf++;o+=R(a+T,b-T,kh+(zt-kh)/2-9,kh+(zt-kh)/2+9,'#e9e7e1','#5d6877',0.6)+fronts();
      doors.forEach(function(q){o+=TXT(a+(q[0]+q[1])/2,(kh+zd)/2,Math.round(q[1]-q[0]),10.5,'#1857c2',-14);});
      lab.push(nf+'통'+(doors.length==1?'(반)':'')+' · '+Math.round(m.w));}
    else if(m.t=='sink'){var bw=ST.sinkw>100?ST.sinkw:(m.w-100),bd=Math.min(450,dp-rr-150),bz=zt-200;
      o+='<path d="M'+X(c-bw/2).toFixed(1)+' '+Z(zt).toFixed(1)+' V'+Z(bz+40).toFixed(1)+' Q'+X(c-bw/2).toFixed(1)+' '+Z(bz).toFixed(1)+' '+X(c-bw/2+40).toFixed(1)+' '+Z(bz).toFixed(1)+' H'+X(c+bw/2-40).toFixed(1)+' Q'+X(c+bw/2).toFixed(1)+' '+Z(bz).toFixed(1)+' '+X(c+bw/2).toFixed(1)+' '+Z(bz+40).toFixed(1)+' V'+Z(zt).toFixed(1)+'" fill="#e3e5e8" stroke="#6a6f77" stroke-width="1.2"/>';
      o+=R(c-25,c+25,bz-70,bz,'#e3e5e8','#6a6f77',1)+fronts();
      doors.forEach(function(q){o+=TXT(a+(q[0]+q[1])/2,(kh+zd)/2-90,Math.round(q[1]-q[0]),10.5,'#1857c2');});
      o+=TXT(c,bz+100,'싱크볼 '+Math.round(bw));
      var sy=fy-(75+bd)*k;
      o+='<rect x="'+X(c-bw/2).toFixed(1)+'" y="'+sy.toFixed(1)+'" width="'+(bw*k).toFixed(1)+'" height="'+(bd*k).toFixed(1)+'" rx="'+(40*k).toFixed(1)+'" fill="#f4f4f2" stroke="#6a6f77" stroke-width="1.2"/>';
      o+='<rect x="'+X(c-bw/2+18).toFixed(1)+'" y="'+(sy+18*k).toFixed(1)+'" width="'+((bw-36)*k).toFixed(1)+'" height="'+((bd-36)*k).toFixed(1)+'" rx="'+(30*k).toFixed(1)+'" fill="#e3e5e8" stroke="#9aa1ab" stroke-width="0.7"/>';
      o+='<circle cx="'+X(c).toFixed(1)+'" cy="'+(sy+bd*k/2).toFixed(1)+'" r="'+(45*k).toFixed(1)+'" fill="#f4f4f2" stroke="#6a6f77"/>';
      lab.push('싱크볼 통 · '+Math.round(m.w));}
    else if(m.t=='cook'){o+=fronts()+TXT(c,(kh+zd)/2,'서랍 '+(draws.length||3)+'단');
      var gw=Math.min(m.w-20,590),gd=Math.min(520,dp-rr-70),cy=fy-(45+gd)*k;
      o+='<rect x="'+X(c-gw/2).toFixed(1)+'" y="'+cy.toFixed(1)+'" width="'+(gw*k).toFixed(1)+'" height="'+(gd*k).toFixed(1)+'" rx="3" fill="#3a3f47" stroke="#22262b"/>';
      [[-0.24,0.3,105],[0.24,0.3,105],[0,0.7,80]].forEach(function(q){o+='<circle cx="'+X(c+gw*q[0]).toFixed(1)+'" cy="'+(cy+gd*k*q[1]).toFixed(1)+'" r="'+(q[2]*k).toFixed(1)+'" fill="none" stroke="#c9ccd2"/>';});
      if(ST.hood&&ST.hood!='none'){var hw=Math.min(650,m.w+50),hd=Math.min(500,dp-rr-40);o+='<rect x="'+X(c-hw/2).toFixed(1)+'" y="'+(cy+gd*k/2-hd*k/2).toFixed(1)+'" width="'+(hw*k).toFixed(1)+'" height="'+(hd*k).toFixed(1)+'" rx="4" fill="#f0a04b" fill-opacity="0.12" stroke="#e07832" stroke-width="1.4" stroke-dasharray="6 4" style="pointer-events:none"/><text x="'+X(c).toFixed(1)+'" y="'+(cy+gd*k/2-hd*k/2-4).toFixed(1)+'" font-size="10" font-weight="bold" fill="#b85a18" text-anchor="middle">후드 (천장에 붙음)</text>';}
      lab.push('인덕션 · '+Math.round(m.w));}
    else if(m.t=='dish'){o+=R(a+2,b-2,kh,zt,'#e3e5e8','#6a6f77',1.2);o+=R(a+2,b-2,zt-110,zt,'#3a3f47','#22262b',1);
      o+='<rect x="'+X(c-30).toFixed(1)+'" y="'+Z(zt-36).toFixed(1)+'" width="'+(60*k).toFixed(1)+'" height="'+(38*k).toFixed(1)+'" fill="#c9ccd2"/>';
      for(var q=0;q<3;q++)o+='<circle cx="'+X(b-50-q*42).toFixed(1)+'" cy="'+Z(zt-55).toFixed(1)+'" r="'+Math.max(1.5,10*k).toFixed(1)+'" fill="#c9ccd2"/>';
      o+='<line x1="'+X(a+m.w*0.2).toFixed(1)+'" y1="'+Z(zt-150).toFixed(1)+'" x2="'+X(b-m.w*0.2).toFixed(1)+'" y2="'+Z(zt-150).toFixed(1)+'" stroke="#6a6f77" stroke-width="2.5" stroke-linecap="round"/>';
      o+=TXT(c,(kh+zt)/2-40,'식세기');lab.push('식세기 · '+Math.round(m.w));}
    else if(m.t=='robo'){var lo=doors.length?Math.min.apply(null,doors.map(function(q){return q[2];}))-2:kh+250;
      o+=R(a,b,lo,zt,'#fbfbf9','#5d6877',0.8)+R(a,a+T,0,zt,'#e9e7e1','#5d6877',0.6)+R(b-T,b,0,zt,'#e9e7e1','#5d6877',0.6)+R(a+T,b-T,lo,lo+T,'#e9e7e1','#5d6877',0.6)+fronts();
      o+='<rect x="'+X(c-175).toFixed(1)+'" y="'+Z(100).toFixed(1)+'" width="'+(350*k).toFixed(1)+'" height="'+(96*k).toFixed(1)+'" rx="'+(40*k).toFixed(1)+'" fill="#f4f4f2" stroke="#6a6f77" stroke-width="1.1"/>';
      o+=TXT(c,(lo+zd)/2,'로청장');lab.push('로청장 · '+Math.round(m.w));}
    else if(m.t=='mang'){o+=fronts();for(var q=1;q<=2;q++)o+=R(a+T+6,b-T-6,kh+(zt-kh)*q/3,kh+(zt-kh)*q/3+10,'#c9ccd2','#5d6877',0.6);o+=TXT(c,zd-60,'망');lab.push('망장 · '+Math.round(m.w));}
    else if(m.t=='rice'){var bh=Math.max(300,Math.min(460,(zt-kh)*0.62)),zb=zt-bh;o+=R(a+T,b-T,zb,zb+T,'#e9e7e1','#5d6877',0.6)+R(a+T+8,b-T-8,zb+T+6,zb+T+16,'#c9ccd2','#5d6877',0.6);
      o+='<rect x="'+X(c-130).toFixed(1)+'" y="'+Z(zb+T+16+230).toFixed(1)+'" width="'+(260*k).toFixed(1)+'" height="'+(230*k).toFixed(1)+'" rx="'+(45*k).toFixed(1)+'" fill="#f4f4f2" stroke="#6a6f77" stroke-width="1.1"/>';
      o+=fronts()+TXT(c,(kh+zb)/2,'서랍')+TXT(c,zb+T+130,'밥솥');lab.push('밥솥장 · '+Math.round(m.w));}
    else{o+=fronts();lab.push(m.name+' · '+Math.round(m.w));}
    if(kh&&m.t!='robo')o+=R(a,b,0,kh,'#dcd9d0','#5d6877',0.7);
    a=b;});
  o+=R(0,tot,zt,HT,'#e1dfd8','#5d6877',0.8);
  CX6=[];a=0;CL.forEach(function(m,i){var b=a+m.w,on=i==ST.sel;CX6.push([X(a),X(b)]);
    o+='<rect x="'+X(a).toFixed(1)+'" y="'+Z(HT).toFixed(1)+'" width="'+(m.w*k).toFixed(1)+'" height="'+(HT*k).toFixed(1)+'" fill="#1f64d6" fill-opacity="'+(on?0.07:0)+'" stroke="'+(on?'#1f64d6':'none')+'" stroke-width="2.4" style="cursor:pointer" onclick="cmd(\'sel:'+(on?-1:i)+'\')"/>';
    o+='<text x="'+X((a+b)/2).toFixed(1)+'" y="'+(by+17)+'" font-size="'+(m.w*k<70?10:12)+'" font-weight="bold" fill="'+(on?'#1f64d6':'#4a5564')+'" text-anchor="middle">'+lab[i]+'</text>';a=b;});
  o+='<text x="340" y="'+(by+33)+'" font-size="11.5" fill="#7a8494" text-anchor="middle">전체 '+Math.round(tot)+' × '+HT+' — 통을 끌어서 순서를 바꿉니다 · 통을 누르고 Delete = 그 통을 뺍니다</text>';
  o+='<rect id="mk6" x="0" y="'+(Z(HT)-4).toFixed(1)+'" width="4" height="'+(HT*k+8).toFixed(1)+'" rx="2" fill="#f08a24" style="display:none;pointer-events:none"/>';
  el('pic6').innerHTML='<svg id="svg6" width="680" height="'+PH+'" viewBox="0 0 680 '+PH+'">'+o+'</svg>';
  var sv=el('svg6');
  function hit(e){var r=sv.getBoundingClientRect(),px=e.clientX-r.left;for(var i=0;i<CX6.length;i++)if(px>=CX6[i][0]&&px<CX6[i][1])return i;return -1;}
  sv.onmousedown=function(e){DR6=hit(e);DX6=e.clientX;};
  sv.onmousemove=function(e){var mk=el('mk6');if(!mk)return;if(DR6<0||Math.abs(e.clientX-DX6)<=8){mk.style.display='none';return;}var t=hit(e);if(t<0||t==DR6){mk.style.display='none';return;}mk.setAttribute('x',((t>DR6?CX6[t][1]:CX6[t][0])-2).toFixed(1));mk.style.display='';};
  sv.onmouseup=function(e){if(DR6<0)return;var a=DR6,t=hit(e);DR6=-1;var mk=el('mk6');if(mk)mk.style.display='none';if(t>=0&&t!=a&&Math.abs(e.clientX-DX6)>8){e.preventDefault();cmd('mv:'+a+':'+t);}};
  sv.onmouseleave=function(){DR6=-1;var mk=el('mk6');if(mk)mk.style.display='none';};}
function render(){if(!ST)return;
  el('size').textContent='박스 '+ST.W+' × '+ST.D+' × 높이 '+ST.H;
  for(var i=1;i<=6;i++)el('st'+i).className='step'+(ST.open==i?' open':'');
  drawTop();var h='';
  ['none','seat','store','mix'].forEach(function(u){var k=0.105,w=dep()*k,sv='<svg viewBox="0 0 150 122" width="150" height="122">'+(u=='mix'?side(u,10,22,0.062,'seat')+side(u,84,22,0.062,'store'):side(u,(150-w)/2,10,k))+'</svg>';
    h+='<div class="card'+(ST.use==u?' on':'')+'" onclick="cmd(\'use:'+u+'\')">'+sv+'<b>'+NM[u]+'</b><span>'+DS[u]+'</span></div>';});
  el('use').innerHTML=h;
  var r='';
  if(ST.use!='none'){r+='<b>'+(ST.use=='seat'?'의자 자리 깊이':'거실 쪽 깊이')+'</b><div class="chips"><button onclick="cmd(\'sd:-1\')">−</button><span class="num">'+rd()+'</span><button onclick="cmd(\'sd:1\')">+</button></div><span class="tip" style="margin:0">주방 쪽 장 깊이 '+(dep()-rd())+'</span>';
    if(ST.use=='mix')r+='<div class="chips" style="margin-left:14px">'+chip(false,'⇄ 의자 · 수납 자리 바꾸기',"cmd('rs')")+'</div><b style="margin-left:8px">의자 자리 폭</b><div class="chips"><button onclick="cmd(\'rw:-1\')">−</button><span class="num">'+ST.rw+'</span><button onclick="cmd(\'rw:1\')">+</button></div>';}
  el('sdrow').innerHTML=r;el('sdrow').style.display=r?'':'none';
  el('s1').textContent='거실 쪽: '+NM[ST.use]+(ST.use!='none'?' '+rd():'');
  el('tt').innerHTML=ST.tops.map(function(t){return chip(t==ST.tt,t+' T',"cmd('tt:"+t+"')");}).join('');el('s2').textContent=ST.tt+' T';
  // ② 상판 두께 그림: 아일랜드를 옆에서 본 모습에 상판만 주황색으로 (두께는 실제 비율)
  (function(){var D=dep(),H=ST.H,r=rd(),u=ST.use,tt=ST.tt,k=0.24,ox=(680-D*k)/2,oy=30,by=oy+H*k,sto=(u=='store'||u=='mix'),kf=ST.kick==1?100:8,kr=ST.rkick==1?100:8;
    var X=function(d){return ox+d*k;},Z=function(z){return by-z*k;};
    var R=function(d0,d1,z0,z1,f,st,sw){return '<rect x="'+X(d0).toFixed(1)+'" y="'+Z(z1).toFixed(1)+'" width="'+Math.max((d1-d0)*k,0.8).toFixed(1)+'" height="'+Math.max((z1-z0)*k,0.8).toFixed(1)+'" fill="'+f+'" stroke="'+(st||'#5d6877')+'" stroke-width="'+(sw||0.9)+'"/>';};
    var T=function(d,z,t,c,sz,an){return '<text x="'+X(d).toFixed(1)+'" y="'+(Z(z)+4).toFixed(1)+'" font-size="'+(sz||11)+'" font-weight="bold" fill="'+c+'" text-anchor="'+(an||'middle')+'">'+t+'</text>';};
    var o='<svg width="680" height="'+(by+24)+'"><rect width="680" height="'+(by+24)+'" rx="8" fill="#eceef2"/><line x1="'+(X(0)-150)+'" y1="'+by+'" x2="'+(X(D)+150)+'" y2="'+by+'" stroke="#9aa3b0" stroke-width="1.4"/>';
    o+=R(r,D-20,kf,H-tt,'#fbfbf9')+R(D-20,D,kf,H-tt-30,'#b0ccf4','#2466d9',1.2)+(kf>50?R(r+10,D-70,0,100,'#dcd9d0'):'');
    if(sto)o+=R(20,r,kr,H-tt,'#fbfbf9')+R(0,20,kr,H-tt-30,'#ddd0f6','#8f6fd6',1.2)+(kr>50?R(70,r-10,0,100,'#dcd9d0'):'')+T((20+r)/2,H/2+20,'거실 쪽','#6b4fb4',12)+T((20+r)/2,H/2-30,'수납장','#6b4fb4',12);
    else if(u=='seat')o+=R(r-18,r,0,H-tt,'#c9ccd2','#7d838c')+stool(X(r*0.42),by,k);
    else o+=R(0,18,0,H-tt,'#c9ccd2','#7d838c');
    o+=R(0,D,H-tt,H,'#f8c9a0','#e07832',1.6);
    o+=T((r+D)/2,H/2+20,'주방 쪽 장','#1857c2',13);
    o+='<line x1="'+(X(D)+14)+'" y1="'+Z(H).toFixed(1)+'" x2="'+(X(D)+14)+'" y2="'+Z(H-tt).toFixed(1)+'" stroke="#b85a18" stroke-width="1.6"/><line x1="'+(X(D)+9)+'" y1="'+Z(H).toFixed(1)+'" x2="'+(X(D)+19)+'" y2="'+Z(H).toFixed(1)+'" stroke="#b85a18" stroke-width="1.6"/><line x1="'+(X(D)+9)+'" y1="'+Z(H-tt).toFixed(1)+'" x2="'+(X(D)+19)+'" y2="'+Z(H-tt).toFixed(1)+'" stroke="#b85a18" stroke-width="1.6"/>';
    o+=T(D+110,H-tt/2,'상판 두께 '+tt+' T','#b85a18',12.5,'start')+T(D+110,H-tt/2-90,'전체 높이 '+H+' 는 그대로','#7a8494',10.5,'start')+T(D+110,H-tt/2-150,'(두꺼워지면 장이 그만큼 낮아짐)','#7a8494',10.5,'start');
    el('tpic').innerHTML=o+'</svg>';})();
  el('fin').innerHTML=['epb','epf','wf','none'].map(function(f){return '<div class="card'+(ST.side==f?' on':'')+'" onclick="cmd(\'side:'+f+'\')">'+finpic(f)+'<b>'+FN[f][0]+'</b><span>'+FN[f][1]+'</span></div>';}).join('');el('s3').textContent=(FN[ST.side]||[''])[0];
  // ④ 걸레받이: 거실 쪽 장 · 주방 쪽 장을 한 그림에 같이 보여 주고 장마다 바로 고른다
  (function(){var D=dep(),H=ST.H,r=rd(),u=ST.use,tt=Math.max(ST.tt,30),k=0.24,ox=(680-D*k)/2,oy=26,by=oy+H*k,kf=ST.kick==1,kr=ST.rkick==1,sto=(u=='store'||u=='mix');
    var X=function(d){return ox+d*k;},Z=function(z){return by-z*k;};
    var R=function(d0,d1,z0,z1,f,st,sw){return '<rect x="'+X(d0).toFixed(1)+'" y="'+Z(z1).toFixed(1)+'" width="'+Math.max((d1-d0)*k,0.8).toFixed(1)+'" height="'+Math.max((z1-z0)*k,0.8).toFixed(1)+'" fill="'+f+'" stroke="'+(st||'#5d6877')+'" stroke-width="'+(sw||0.9)+'"/>';};
    var T=function(d,z,t,c,sz,an){return '<text x="'+X(d).toFixed(1)+'" y="'+(Z(z)+4).toFixed(1)+'" font-size="'+(sz||11)+'" font-weight="bold" fill="'+c+'" text-anchor="'+(an||'middle')+'">'+t+'</text>';};
    var o='<svg width="680" height="'+(by+34)+'"><rect width="680" height="'+(by+34)+'" rx="8" fill="#eceef2"/><line x1="'+(X(0)-150)+'" y1="'+by+'" x2="'+(X(D)+150)+'" y2="'+by+'" stroke="#9aa3b0" stroke-width="1.4"/>';
    var zf=kf?100:8,zr=kr?100:8;
    o+=R(r,D-20,zf,H-tt,'#fbfbf9')+R(D-20,D,zf,H-tt-30,'#b0ccf4','#2466d9',1.4);
    o+=kf?R(r+10,D-70,0,100,'#f8c9a0','#e07832',1.6):R(r+10,D-20,0,8,'#f8c9a0','#e07832',1.2);
    if(sto){o+=R(20,r,zr,H-tt,'#fbfbf9')+R(0,20,zr,H-tt-30,'#ddd0f6','#8f6fd6',1.4)+(kr?R(70,r-10,0,100,'#f8c9a0','#e07832',1.6):R(20,r-10,0,8,'#f8c9a0','#e07832',1.2));
      o+=T((20+r)/2,H/2+40,'거실 쪽','#6b4fb4',12)+T((20+r)/2,H/2-10,'수납장','#6b4fb4',12)+T(-40,50,kr?'걸레받이 100 →':'걸레받이 없음 (문이 바닥까지) →',kr?'#b85a18':'#7a8494',11,'end');}
    else if(u=='seat'){o+=R(r-18,r,0,H-tt,'#c9ccd2','#7d838c')+stool(X(r*0.42),by,k)+T(r/2,H-tt-90,'의자 자리','#7a4310',11.5);}
    else o+=R(0,18,0,H-tt,'#c9ccd2','#7d838c');
    o+=R(0,D,H-tt,H,'#e1dfd8');
    o+=T((r+D)/2,H/2+40,'주방 쪽 장','#1857c2',13)+T((r+D)/2,H/2-20,'(문 · 깊이 '+Math.round(D-r)+')','#7a8494',10.5);
    o+=T(D+40,50,kf?'← 걸레받이 100':'← 걸레받이 없음 (문이 바닥까지)',kf?'#b85a18':'#7a8494',11,'start');
    o+=T(D+40,H-120,'← 주방','#1857c2',11.5,'start')+T(-40,H-120,'거실 →','#6b4fb4',11.5,'end');
    el('kpic').innerHTML=o+'</svg>';
    var h='';
    if(sto)h+='<b style="min-width:76px;color:#6b4fb4;font-weight:bold">거실 쪽 장</b><div class="chips" style="margin-right:36px">'+chip(kr,'걸레받이 있음',"cmd('rkick:1')")+chip(!kr,'없음',"cmd('rkick:0')")+'</div>';
    h+='<b style="min-width:76px;color:#1857c2;font-weight:bold">주방 쪽 장</b><div class="chips">'+chip(kf,'걸레받이 있음',"cmd('kick:1')")+chip(!kf,'없음',"cmd('kick:0')")+'</div>';
    el('kick').innerHTML=h;
    el('s4').textContent=sto?('주방 쪽 '+(kf?'있음':'없음')+' · 거실 쪽 '+(kr?'있음':'없음')):(kf?'있음':'없음');})();
  // ⑤ 손잡이: ① 장을 고르고 → ② 그 장의 손잡이 카드를 고른다. 위 그림은 두 장의 윗부분을 크게 (카드와 같은 모양으로)
  (function(){var D=dep(),H=ST.H,r=rd(),u=ST.use,tt=Math.max(ST.tt,12),sto=(u=='store'||u=='mix'),RH=(sto&&ST.hleg=='r');
    var SH=330,k=Math.min(0.5,400/D),ox=(680-D*k)/2,oy=26,zb=H-SH,by=oy+SH*k,PH=by+26;
    var X=function(d){return ox+d*k;},Z=function(z){return by-(z-zb)*k;};
    var R=function(d0,d1,z0,z1,f,st,sw,rx){var a=Math.min(d0,d1),b=Math.max(d0,d1);return '<rect x="'+X(a).toFixed(1)+'" y="'+Z(z1).toFixed(1)+'" width="'+Math.max((b-a)*k,0.8).toFixed(1)+'" height="'+Math.max((z1-z0)*k,0.8).toFixed(1)+'" fill="'+f+'" stroke="'+(st||'#7a8494')+'" stroke-width="'+(sw||1)+'"'+(rx?' rx="'+rx+'"':'')+' style="pointer-events:none"/>';};
    var PG=function(pts,f,st,sw){return '<polygon points="'+pts.map(function(q){return X(q[0]).toFixed(1)+','+Z(q[1]).toFixed(1);}).join(' ')+'" fill="'+f+'" stroke="'+st+'" stroke-width="'+(sw||1)+'" style="pointer-events:none"/>';};
    var T=function(d,z,t,c,sz,an){return '<text x="'+X(d).toFixed(1)+'" y="'+(Z(z)+4).toFixed(1)+'" font-size="'+(sz||11)+'" font-weight="bold" fill="'+c+'" text-anchor="'+(an||'middle')+'" style="pointer-events:none">'+t+'</text>';};
    var zt=H-tt,HN={chan:'목찬넬',bevel:'빗각도어',knob:'원형 손잡이',pull:'ㄷ자 손잡이',push:'푸시'},BLU2='#1f64d6';
    // 한쪽 장의 문 윗부분: f = 문 겉면 자리, s = 안쪽 방향 (+1 / -1), kind = 손잡이. 카드 그림과 같은 모양
    var head=function(f,s,kind,dcol,dst){var q='',dt=(kind=='chan'||kind=='bevel')?zt-30:zt-3,i=function(v){return f+s*v;};
      if(kind=='chan'){q+=PG([[i(20),dt-40],[i(58),dt-40],[i(58),zt],[i(68),zt],[i(68),dt-50],[i(20),dt-50]],'#dcc9a8','#7a5f3a',1.2);           // ㄴ자 목찬넬
        q+=R(i(70),i(95),zt-12,zt,'#c8ad84','#7a5f3a')+R(i(0),i(18),zb,dt,dcol,dst,1.4);
        q+='<polyline points="'+X(i(-45)).toFixed(1)+','+Z(dt+16).toFixed(1)+' '+X(i(30)).toFixed(1)+','+Z(dt+14).toFixed(1)+' '+X(i(36)).toFixed(1)+','+Z(dt-22).toFixed(1)+'" fill="none" stroke="#c0392b" stroke-width="3.5" stroke-linejoin="round" stroke-linecap="round" style="pointer-events:none"/>';}
      else if(kind=='bevel'){q+=R(i(20),i(38),dt-25,zt,'#cfe0f5',BLU2,1.2)+PG([[i(0),zb],[i(0),dt],[i(6),dt],[i(18),dt-20],[i(18),zb]],dcol,dst,1.4);
        q+='<polyline points="'+X(i(-45)).toFixed(1)+','+Z(dt+16).toFixed(1)+' '+X(i(4)).toFixed(1)+','+Z(dt+14).toFixed(1)+' '+X(i(14)).toFixed(1)+','+Z(dt-4).toFixed(1)+'" fill="none" stroke="#c0392b" stroke-width="3.5" stroke-linejoin="round" stroke-linecap="round" style="pointer-events:none"/>';}
      else{q+=R(i(22),i(52),zt-12,zt,'#c8ad84','#7a5f3a')+R(i(0),i(18),zb,dt,dcol,dst,1.4);
        if(kind=='push')q+=R(i(18),i(30),zt-26,zt-14,'#59616c','#59616c',1,3)+'<path d="M'+X(i(-48)).toFixed(1)+' '+Z(dt-70).toFixed(1)+' L'+X(i(-8)).toFixed(1)+' '+Z(dt-70).toFixed(1)+'" stroke="#1f64d6" stroke-width="2" fill="none" marker-end="url(#ar)"/>'+T(i(-30),dt-48,'누름','#1f64d6',10);
        else if(kind=='knob')q+=R(i(-14),i(0),dt-50,dt-40,'#fff','#7a8494')+R(i(-26),i(-14),dt-62,dt-28,'#fff','#7a8494',1,4);
        else q+=R(i(-28),i(0),dt-52,dt-40,'#fff','#7a8494',1,5);}
      return q;};
    var o='<svg width="680" height="'+PH+'"><defs><marker id="ar" markerWidth="7" markerHeight="7" refX="6" refY="3.5" orient="auto"><path d="M0 0 L7 3.5 L0 7 z" fill="#1f64d6"/></marker></defs><rect width="680" height="'+PH+'" rx="8" fill="#eceef2"/>';
    var fh=ST.hand,rh=ST.reh;
    // 누르는 자리 (장마다) — 고른 장은 파란 테두리
    var hit=function(d0,d1,on,js){return '<rect x="'+X(d0).toFixed(1)+'" y="'+(oy-10)+'" width="'+((d1-d0)*k).toFixed(1)+'" height="'+(SH*k+14).toFixed(1)+'" rx="6" fill="#1f64d6" fill-opacity="'+(on?0.06:0)+'" stroke="'+(on?'#1f64d6':'none')+'" stroke-width="2.4" style="cursor:pointer" onclick="'+js+'"/>';};
    o+=R(r+(sto?0:0),D-18,zb,zt,'#f5f3ee','#7a8494',1.2);
    if(sto)o+=R(18,r,zb,zt,'#f5f3ee','#7a8494',1.2);
    else if(u=='seat')o+=R(r-18,r,zb,zt,'#c9ccd2','#7d838c')+T(r/2,zt-70,'의자 자리','#7a4310',11.5);
    else o+=R(0,18,zb,zt,'#c9ccd2','#7d838c');
    o+=head(D,-1,fh,'#e7f0fb',BLU2);
    if(sto)o+=head(0,1,rh,'#efe8fb','#8f6fd6');
    o+=R(sto?0:(u=='seat'?0:0),D,zt,H,'#fde3c8','#e07832',1.4)+T(D/2,H-tt/2,'상판','#b85a18',10);
    o+=T((r+D)/2,zt-150,'주방 쪽 장','#1857c2',13)+T((r+D)/2,zt-185,HN[fh],'#b85a18',12);
    if(sto)o+=T(Math.max(r/2+9,70),zt-150,'거실 쪽','#6b4fb4',12.5)+T(Math.max(r/2+9,70),zt-185,'수납장','#6b4fb4',12.5)+T(Math.max(r/2+9,70),zt-220,HN[rh],'#b85a18',12);
    o+=T(D+60,zt-90,'← 주방','#1857c2',11.5,'start')+(sto?T(-60,zt-90,'거실 →','#6b4fb4',11.5,'end'):'');
    o+=hit(r,D+40/k*0+ (30),!RH&&sto,"cmd('hleg:f')");
    if(sto)o+=hit(-30,r,RH,"cmd('hleg:r')");
    o+='<text x="340" y="'+(PH-8)+'" font-size="10.5" fill="#7a8494" text-anchor="middle">(장의 윗부분만 크게 그린 그림입니다)</text>';
    el('hpic').innerHTML=o+'</svg>';
    el('hlegrow').style.display=sto?'':'none';
    el('hlegs').innerHTML=chip(!RH,'주방 쪽 장',"cmd('hleg:f')")+chip(RH,'거실 쪽 수납장',"cmd('hleg:r')");
    var LEG='<span style="display:inline-block;width:26px;height:4px;background:#c0392b;vertical-align:middle;margin:0 6px 0 12px"></span>손가락이 들어가는 길 <span style="display:inline-block;width:26px;height:9px;background:#c8ad84;border:1px solid #7a5f3a;vertical-align:middle;margin:0 6px 0 10px"></span>보강목';
    if(RH){el('htip').innerHTML='<b style="color:#6b4fb4">거실 쪽 수납장</b>의 손잡이를 고르세요 — 옆에서 본 문 윗부분 (왼쪽이 앞)'+LEG;
      var rc=function(k2,pic,t,d){return '<div class="card'+(ST.rhand==k2?' on':'')+'" style="width:158px;text-align:left" onclick="cmd(\'rhand:'+k2+'\')">'+hv(pic)+'<b>'+t+'</b><span>'+d+'</span></div>';};
      el('hand').innerHTML=rc('push','push','푸시','손잡이 없이 눌러서 엽니다<br>문이 상판 밑까지')+rc('chan','chan','목찬넬','ㄴ자 목찬넬 · 문 위 틈 30')+rc('knob','knob','원형 손잡이','화이트 원형 30<br>문이 상판 밑까지')+rc('pull','pull','ㄷ자 손잡이','화이트 96 · 가로로<br>문이 상판 밑까지');}
    else{el('htip').innerHTML='<b style="color:#1857c2">주방 쪽 장</b>의 손잡이를 고르세요 — 옆에서 본 문 윗부분 (왼쪽이 앞)'+LEG;
      var hc=function(k2,d){return '<div class="card'+(ST.hand==k2?' on':'')+'" style="width:158px;text-align:left" onclick="cmd(\'hand:'+k2+'\')">'+hv(k2)+'<b>'+ST.hands[k2]+'</b><span>'+d+'</span></div>';};
      el('hand').innerHTML=hc('chan','ㄴ자 목찬넬 · 문 위 틈 30')+hc('bevel','틈 30 · 틈 뒤는 서라운딩<br>문 윗날을 안쪽으로 깎음')+hc('knob','화이트 원형 30<br>문이 상판 밑까지')+hc('pull','화이트 96 · 가로로<br>문이 상판 밑까지');}
    el('s5').textContent=sto?('주방 쪽 '+(ST.hands[fh]||'')+' · 거실 쪽 '+HN[rh]):(ST.hands[fh]||'');})();
  drawCells();
  var sto=(ST.use=='store'||ST.use=='mix'),RV=(ST.leg=='r'&&sto);
  el('legrow').style.display=sto?'':'none';el('legs6').innerHTML=chip(!RV,'주방 쪽 장',"cmd('leg:f')")+chip(RV,'거실 쪽 수납장',"cmd('leg:r')");
  // 누른 통의 옵션: 서랍 단 수 · 문짝 수 · 폭
  (function(){var cl=RV?ST.rcells:ST.cells,m=(ST.sel>=0)?cl[ST.sel]:null,h='';
    if(m){h+='<b style="color:#1f64d6;font-weight:bold">'+m.name+'</b>';
      if(m.t=='drawer'||m.t=='cook')h+='<b style="margin-left:10px">서랍</b><div class="chips">'+chip(m.n==2,'2단',"cmd('cell:n:2')")+chip(m.n!=2,'3단',"cmd('cell:n:3')")+'</div>';
      if(m.t=='sink')h+='<b style="margin-left:10px">문</b><div class="chips">'+chip(m.dn!=3,'2짝',"cmd('cell:dn:2')")+chip(m.dn==3,'3짝',"cmd('cell:dn:3')")+'</div>';
      if(m.t=='door')h+='<b style="margin-left:10px">문</b><div class="chips">'+chip(!m.dn,'자동',"cmd('cell:dn:0')")+chip(m.dn==1,'1짝',"cmd('cell:dn:1')")+chip(m.dn==2,'2짝',"cmd('cell:dn:2')")+'</div>';
      if(m.t=='door'||m.t=='drawer'||m.t=='mang'||m.t=='rice'||m.t=='robo'||m.t=='cook')h+='<b style="margin-left:10px">폭</b><div class="chips">'+chip(m.cw==0,'자동',"cmd('cell:w:auto')")+'<button onclick="cmd(\'cell:w:-1\')">−50</button><span class="num">'+Math.round(m.w)+'</span><button onclick="cmd(\'cell:w:1\')">+50</button></div>';
      if(m.t=='sink')h+='<span class="tip" style="margin:0 0 0 10px">폭은 싱크볼에 맞춰집니다 (볼 폭 + 100)</span>';
      if(m.t=='dish')h+='<span class="tip" style="margin:0 0 0 10px">폭은 식세기 크기 그대로입니다</span>';}
    el('cellopt').innerHTML=h;el('cellopt').style.display=h?'':'none';})();
  var ad='';for(var t in ST.add){if(RV&&'door drawer mang'.indexOf(t)<0)continue;var one=('sink cook dish rice robo'.indexOf(t)>=0);ad+=chip(one&&ST.have.indexOf(t)>=0,ST.add[t]+(one?'':' 추가'),"cmd('add:"+t+"')");}
  ad+=chip(false,'초기화',"cmd('reset')");el('add').innerHTML=ad;
  // 제품 고르기 (하부장 ⑥ 과 같은 방식): 넣어 둔 것만 탭으로 나오고, 고르면 바로 바뀐다
  (function(){var A=ST.appl||{cook:[],dish:[],robo:[]},NMS={sink:'싱크볼',cook:'인덕션',dish:'식세기',robo:'로청장'},op='',esc=function(v){return (''+v).replace(/'/g,"\\'");};
    var has=function(t){return t=='hood'?ST.have.indexOf('cook')>=0:ST.have.indexOf(t)>=0;},SHOW=ST.show;NMS.hood='후드';
    if(RV){el('opt6').innerHTML='';return;}
    if(SHOW&&!has(SHOW))SHOW='';
    if(!SHOW)['sink','cook','dish','robo'].forEach(function(t){if(!SHOW&&has(t))SHOW=t;});
    var tabs='';['sink','cook','hood','dish','robo'].forEach(function(t){if(has(t))tabs+=chip(SHOW==t,NMS[t]+' 고르기',"cmd('show:"+t+"')");});
    if(tabs)op+='<div class="line" style="margin-top:8px"><div class="chips">'+tabs+'</div></div>';
    if(SHOW=='sink'){
      op+='<div class="tip" style="margin-top:6px">싱크볼 고르기 (소스 보관함 · 싱크볼 탭)</div><div class="cards">';
      if(!ST.sinks.length)op+='<div class="tip">소스 보관함의 싱크볼 탭이 비어 있습니다.</div>';
      ST.sinks.forEach(function(q){op+='<div class="card'+(q.id==ST.sink?' on':'')+'" style="width:150px" onclick="cmd(\'pick:sink:'+esc(q.id)+'\')">'+(q.img?'<img src="'+q.img+'" style="width:120px;height:80px;object-fit:contain">':'')+'<b>'+q.name+'</b><span>볼 '+q.w+' → 통 '+(q.w+100)+'</span></div>';});
      op+='</div><div class="tip" style="margin-top:8px">수전 고르기 (소스 보관함 · 주방수전 탭) — 싱크볼 뒤 상판 위에 같이 놓입니다</div><div class="cards">';
      op+='<div class="card'+(ST.faucet=='none'?' on':'')+'" style="width:150px" onclick="cmd(\'pick:faucet:none\')"><b>없음</b><span>수전을 넣지 않음</span></div>';
      (ST.faucets||[]).forEach(function(q){op+='<div class="card'+(q.id==ST.faucet?' on':'')+'" style="width:150px" onclick="cmd(\'pick:faucet:'+esc(q.id)+'\')">'+(q.img?'<img src="'+q.img+'" style="width:120px;height:80px;object-fit:contain">':'')+'<b>'+q.name+'</b></div>';});
      op+='</div>';
    }else if(SHOW=='hood'){
      op+='<div class="tip" style="margin-top:6px">후드 고르기 (소스 보관함 · 후드 탭) — 만들기를 누르면 인덕션 한가운데 위, 천장에 붙여서 답니다</div><div class="cards">';
      op+='<div class="card'+(ST.hood=='none'?' on':'')+'" style="width:150px" onclick="cmd(\'pick:hood:none\')"><b>없음</b><span>후드를 달지 않음</span></div>';
      if(!(ST.hoods||[]).length)op+='<div class="tip">소스 보관함의 후드 탭이 비어 있습니다.</div>';
      (ST.hoods||[]).forEach(function(q){op+='<div class="card'+(q.id==ST.hood?' on':'')+'" style="width:170px" onclick="cmd(\'pick:hood:'+esc(q.id)+'\')">'+(q.img?'<img src="'+q.img+'" style="width:140px;height:100px;object-fit:contain">':'')+'<b>'+q.name+'</b>'+(q.isl?'<span>아일랜드용</span>':'<span>벽 붙이는 후드</span>')+'</div>';});
      op+='</div>';
    }else if(SHOW=='cook'||SHOW=='dish'||SHOW=='robo'){
      var cur={cook:ST.cookid,dish:ST.dishid,robo:ST.roboid}[SHOW],lst=A[SHOW]||[];
      op+='<div class="tip" style="margin-top:6px">'+NMS[SHOW].replace('로청장','로봇청소기')+' 고르기 (다빈 가전의 제품)</div><div class="cards">';
      if(SHOW=='robo')op+='<div class="card'+(cur=='none'?' on':'')+'" style="width:168px;text-align:left" onclick="cmd(\'pick:robo:none\')"><b>자리만</b><span>로봇청소기는 넣지 않음</span></div>';
      if(!lst.length)op+='<div class="tip">다빈 가전 루비가 없어 제품을 고를 수 없습니다.</div>';
      lst.forEach(function(q){op+='<div class="card'+(q.id==cur?' on':'')+'" style="width:168px;text-align:left" onclick="cmd(\'pick:'+SHOW+':'+esc(q.id)+'\')"><b>'+q.name+'</b>'+(q.sub?'<span>'+q.sub+'</span>':'')+'</div>';});
      op+='</div>';}
    el('opt6').innerHTML=op;})();
  el('s6').textContent=ST.cells.map(function(m){return m.name;}).join(' · ');
  el('hint').textContent=ST.error||ST.note||'';}
function setS(s){ST=s;try{render();}catch(e){try{sketchup.jslog('render: '+e.message);}catch(x){}el('hint').textContent='화면 오류: '+e.message;}}
document.addEventListener('keydown',function(e){
  if(e.key==' '||e.code=='Space'){e.preventDefault();try{sketchup.space();}catch(x){}}
  if((e.key=='Delete'||e.key=='Backspace')&&ST&&ST.sel>=0){e.preventDefault();cmd('rm:'+ST.sel);}});
/*STATE*/
</script></body></html>
      HTML
    end
  end
end

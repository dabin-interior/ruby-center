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

  def self.state(tab = cur_tab)
    its = items(tab).map do |nm|
      png = File.join(root, tab, "#{nm}.png")
      img = File.exist?(png) ? 'data:image/png;base64,' + Base64.strict_encode64(File.binread(png)) : ''
      { name: nm, img: img }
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
      ok = tmp.definition.save_as(path)
      tmp.definition.save_thumbnail(File.join(dir, "#{nm}.png")) if ok
    rescue StandardError => e
      log("저장 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
      UI.messagebox("저장하지 못했습니다.\n#{e.class}: #{e.message}")
    ensure
      # 모델은 건드리지 않은 상태로 되돌린다 (파일만 남는다)
      model.abort_operation
    end
    log("저장: #{tab}/#{nm} #{ok ? '성공' : '실패'} (#{sel.size}개)")
    UI.messagebox('저장하지 못했습니다.') unless ok
    ok
  end

  # 불러오기: 마우스에 붙여서 원하는 자리에 놓는다
  # ---------------------------------------------------------------
  # 벽에 대고 넣기: 벽 면에 마우스를 대면 소스가 벽 앞으로 나오게 돌려 놓는다. Tab 으로 방향을 바꾸면 그 소스의 방향을 기억한다.
  # 이름에 '매립' 이 들어간 소스는 앞판만 벽 면에 남고 몸통은 벽 속으로 들어가며, 그 자리의 벽(겹이 여러 개여도)을 뚫는다.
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
      File.write(side(tab, name), JSON.generate('back' => back), encoding: 'UTF-8')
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
    def self.recess(defn)
      pts = points(defn)
      return nil if pts.size < 8
      b = defn.bounds
      lo = [b.min.x.to_f, b.min.y.to_f, b.min.z.to_f]; hi = [b.max.x.to_f, b.max.y.to_f, b.max.z.to_f]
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
    def self.frame(defn, p, n, back, embed)
      b = defn.bounds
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
      shift = Geom::Vector3d.linear_combination(pu - du.min, right, pi - (di.max - embed), into)
      shift = shift + Geom::Vector3d.new(0, 0, p.z.to_f - dz.min)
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

    # 벽 뚫기: rect = 벽 면 위의 몸통 자리 네 꼭짓점(월드), into = 벽 속 방향, depth = 들어가는 깊이, skip = 방금 넣은 소스
    # 그 깊이 안에 있는 겹(타일 겹, 벽 겹 …)마다 몸통 모양대로 구멍을 낸다. 돌려주는 값: 뚫은 겹 수
    def self.cut(model, rect, into, depth, skip)
      ctr = Geom::Point3d.linear_combination(0.5, rect[0], 0.5, rect[2])
      from = ctr.offset(into, -2.0 * MM)
      done = 0
      12.times do
        hit = ray(model, from, into, skip)
        break unless hit
        dist = (hit[0] - ctr) % into
        break if dist > depth - 0.5 * MM
        path = hit[1]
        face = path.last
        break unless face.is_a?(Sketchup::Face)
        boxes = path[0...-1]
        shared = boxes.select { |e| e.respond_to?(:make_unique) && e.definition.count_instances > 1 }
        unless shared.empty?
          shared.each(&:make_unique)          # 같은 벽이 다른 곳에도 복사돼 있으면 이것만 따로 떼어 뚫는다
          next
        end
        tr = Geom::Transformation.new
        boxes.each { |e| tr *= e.transformation }
        inv = tr.inverse
        ents = boxes.empty? ? model.entities : boxes.last.definition.entities
        nw = face.normal.transform(tr)
        break if (nw % into).abs < 0.98 * nw.length.to_f       # 벽 면과 나란하지 않은 면이면 그만둔다
        plane = face.plane
        loc = rect.map { |q| q.offset(into, dist).transform(inv).project_to_plane(plane) }
        linto = into.transform(inv); linto.normalize!
        # 이 겹의 두께: 같은 덩어리 안에서, 이 면 뒤쪽에 나란히 있고 몸통 한가운데를 덮는 면까지의 거리 (타일과 벽이 딱 붙어 있어도 헷갈리지 않게 덩어리 안에서만 찾는다)
        lc = ctr.offset(into, dist).transform(inv)
        thick = nil
        ents.grep(Sketchup::Face).each do |g|
          next if g == face || !g.normal.parallel?(face.normal)
          q = lc.project_to_plane(g.plane)
          t = (q - lc) % linto
          next if t < 0.3 * MM || t > 800 * MM || (thick && t >= thick)
          next if [Sketchup::Face::PointOutside, Sketchup::Face::PointNotOnPlane].include?(g.classify_point(q))
          thick = t
        end
        inner = ents.add_face(loc)
        break unless inner && inner.valid?
        rem = depth - dist
        if thick
          cutd = [rem, thick].min
          inner.pushpull(inner.normal % linto > 0 ? cutd : -cutd)
          done += 1
          break if cutd < thick - 0.05 * MM                    # 이 겹 안에서 몸통이 끝났다
          from = ctr.offset(into, dist + thick - 0.2 * MM)       # 뒤 겹이 딱 붙어 있어도 그 앞면을 놓치지 않게 살짝 앞에서 다시 쏜다
        else
          inner.erase!                                         # 두께 없는 한 장짜리 면: 구멍만 낸다
          done += 1
          from = ctr.offset(into, dist + 0.2 * MM)
        end
      end
      done
    end

    # 실제로 넣기. 돌려주는 값: [넣은 소스, 뚫은 겹 수]
    def self.put(model, defn, p, n, back, rec)
      embed = (n && rec) ? rec[:embed] : 0.0
      fr = frame(defn, p, n, back, embed)
      inst = model.active_entities.add_instance(defn, model.edit_transform.inverse * fr[:tr])
      holes = 0
      if n && rec
        mn, mx = rec[:box]
        # 몸통 상자의 여덟 꼭짓점을 놓인 자리로 옮겨, 벽 면(판 뒷면) 위의 네모로 만든다
        cs = [0, 1].product([0, 1], [0, 1]).map { |i, j, k| Geom::Point3d.new(i.zero? ? mn[0] : mx[0], j.zero? ? mn[1] : mx[1], k.zero? ? mn[2] : mx[2]).transform(fr[:tr]) }
        us = cs.map { |q| Geom::Vector3d.new(q.x, q.y, q.z) % fr[:right] }; zs = cs.map { |q| q.z.to_f }
        wall = Geom::Vector3d.new(p.x, p.y, p.z) % fr[:into]
        mk = lambda { |u, z| Geom::Point3d.new(0, 0, z).offset(fr[:right], u).offset(fr[:into], wall) }
        rect = [mk.call(us.min, zs.min), mk.call(us.max, zs.min), mk.call(us.max, zs.max), mk.call(us.min, zs.max)]
        holes = cut(model, rect, fr[:into], embed, inst)
      end
      [inst, holes]
    end

    class Tool
      @@cursor = nil unless defined?(@@cursor)

      def initialize(defn, tab, name)
        @defn = defn; @tab = tab; @name = name
        @rec = name.include?('매립') ? Place.recess(defn) : nil
        saved = Place.memo(tab, name)['back']
        @back = saved.is_a?(Integer) ? saved % 8 : (@rec ? @rec[:back] : guess)
      end

      # 매립형이 아닌 소스의 첫 방향: 저장된 그대로 세워서, 저장할 때의 뒤쪽(y가 큰 쪽)을 벽에 붙인다.
      # 길쭉한 것이 납작하게 누운 채 저장돼 있으면(슬라이드바 수전처럼 길이 900 이상에 높이가 가장 작은 것) 벽에 세워 붙인다.
      def guess
        b = @defn.bounds
        x = b.width.to_f; y = b.height.to_f; z = b.depth.to_f
        z < x && z < y && [x, y].max >= 900 * MM ? 4 : 0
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
        Sketchup.status_text = "소스 보관함 — #{@name}: 벽 면에 대면 벽 앞으로 붙습니다#{@rec ? ' (매립형: 몸통이 벽 속으로 들어가고 벽을 뚫습니다)' : ''}. 클릭 = 넣기 · Tab = 방향 바꾸기 (지금 #{@back + 1}/8, 1~4 세운 채 돌리기 · 5~8 눕혀 저장된 것 세워 붙이기) · Esc/스페이스 = 그만"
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
        f = @ip.face
        if f
          nn = f.normal.transform(@ip.transformation)
          if nn.length.to_f > 1.0e-9
            nn.normalize!
            if nn.z.abs < 0.3
              nn.reverse! if nn % view.camera.direction > 0       # 보고 있는 쪽이 방 쪽
              n = nn
            end
          end
        end
        @wall = n
        @fr = Place.frame(@defn, @ip.position, n, @back, (n && @rec) ? @rec[:embed] : 0.0)
      rescue StandardError => e
        DabinLibrary.log("자리 찾기 오류: #{e.class}: #{e.message}")
        @fr = nil
      end

      def onMouseMove(_flags, x, y, view)
        @lx = x; @ly = y
        locate(view, x, y)
        view.tooltip = @ip.tooltip if @ip.valid?
        view.invalidate
      end

      def onKeyDown(key, _repeat, _flags, view)
        return false unless key == 9
        @back = (@back + 1) % 8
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
          cz = four.map { |q| q.z.to_f }.inject(:+) / 4.0
          four.sort_by { |q| Math.atan2(q.z.to_f - cz, (Geom::Vector3d.new(q.x, q.y, q.z) % @fr[:right]) - cx) }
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
          inst, holes = Place.put(model, @defn, @ip.position, @wall, @back, @rec)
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
    <div class="grid" id="grid"></div>
  </div>
</div>
<script>
var st={tabs:[],tab:'',items:[]};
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
      else{sketchup.select_tab(t);}
    };
  });
  var g='';
  if(!s.items.length){
    g='<div class="empty">이 탭은 아직 비어 있습니다.<br>모델에서 소스(그룹·컴포넌트)를 한 번 클릭해 선택한 뒤<br><b>선택한 소스 저장</b>을 누르세요.</div>';
  }
  s.items.forEach(function(it,i){
    g+='<div class="card" data-i="'+i+'" title="'+esc(it.name)+' — 누르면 모델에 넣습니다"><span class="ren" data-a="ren" title="이름 바꾸기">✎</span><span class="del" data-a="del" title="지우기">×</span>'+
       '<div class="im">'+(it.img?'<img src="'+it.img+'">':'')+'</div><div class="nm">'+esc(it.name)+'</div></div>';
  });
  el('grid').innerHTML=g;
  Array.prototype.forEach.call(el('grid').querySelectorAll('.card'),function(d){
    d.onclick=function(e){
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
      dlg.add_action_callback('place') { |_c, t, n| lib.place(lib.u8(t), lib.u8(n)) }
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

# encoding: UTF-8
# 다빈 가전 - 벽걸이 TV: 삼성·LG 대표 제품을 인치별로 골라 벽을 클릭해 건다 (아무것도 뚫지 않는다).
require 'sketchup.rb'
require 'json'

module DabinAppliance
  module Tv
    MM = 1.0 / 25.4 unless defined?(MM)
    DICT = 'DabinAppliance' unless defined?(DICT)
    GAP = 20.0        # 벽과 TV 뒷면 사이 (삼성 슬림핏 벽걸이 최소 19.5mm 기준. LG 도 같은 값으로 가정)

    # w·h·d = 스탠드 뺀 가로·세로·두께 (판매처 규격표). look: bump = 위는 얇은 패널 + 아래 뒤에 두꺼운 함, slab = 전체가 같은 두께
    LIST = [
      { id: 'ss42', brand: '삼성', inch: 42, name: 'OLED SH90', code: 'KQ42SH90', w: 934.0, h: 543.0, d: 40.0, vesa: [200, 200], look: 'bump' },
      { id: 'ss43', brand: '삼성', inch: 43, name: 'Neo QLED QNH70', code: 'KQ43QNH70', w: 966.0, h: 559.0, d: 26.0, vesa: [200, 200], look: 'slab' },
      { id: 'ss48', brand: '삼성', inch: 48, name: 'OLED SH90', code: 'KQ48SH90', w: 1069.0, h: 620.0, d: 40.0, vesa: [300, 200], look: 'bump' },
      { id: 'ss55', brand: '삼성', inch: 55, name: 'OLED SH85', code: 'KQ55SH85', w: 1226.0, h: 706.0, d: 34.0, vesa: [300, 200], look: 'bump' },
      { id: 'ss65', brand: '삼성', inch: 65, name: 'OLED SH90', code: 'KQ65SH90', w: 1444.0, h: 832.0, d: 40.0, vesa: [300, 200], look: 'bump' },
      { id: 'ss75', brand: '삼성', inch: 75, name: 'Neo QLED QNH70', code: 'KQ75QNH70', w: 1678.0, h: 960.0, d: 27.0, vesa: [400, 400], look: 'slab' },
      { id: 'ss77', brand: '삼성', inch: 77, name: 'OLED SH90', code: 'KQ77SH90', w: 1719.0, h: 988.0, d: 45.0, vesa: [400, 300], look: 'bump' },
      { id: 'ss83', brand: '삼성', inch: 83, name: 'OLED SH90', code: 'KQ83SH90', w: 1851.0, h: 1063.0, d: 45.0, vesa: [400, 300], look: 'bump' },
      { id: 'ss85', brand: '삼성', inch: 85, name: 'Neo QLED QNH80', code: 'KQ85QNH80', w: 1889.0, h: 1083.0, d: 53.0, vesa: [600, 400], look: 'slab' },
      { id: 'lg42', brand: 'LG', inch: 42, name: '올레드 evo AI', code: 'OLED42C6', w: 932.0, h: 540.0, d: 41.0, vesa: [300, 200], look: 'bump' },
      { id: 'lg48', brand: 'LG', inch: 48, name: '올레드 evo AI', code: 'OLED48C6', w: 1071.0, h: 620.0, d: 47.0, vesa: [300, 200], look: 'bump' },
      { id: 'lg55', brand: 'LG', inch: 55, name: '올레드 evo AI', code: 'OLED55C6', w: 1222.0, h: 703.0, d: 45.1, vesa: [300, 200], look: 'bump' },
      { id: 'lg65', brand: 'LG', inch: 65, name: '올레드 evo AI', code: 'OLED65C6', w: 1441.0, h: 826.0, d: 45.1, vesa: [300, 200], look: 'bump' },
      { id: 'lg75', brand: 'LG', inch: 75, name: 'QNED evo AI', code: '75QNED86B', w: 1677.0, h: 965.0, d: 31.0, vesa: [400, 300], look: 'slab' },
      { id: 'lg77', brand: 'LG', inch: 77, name: '올레드 evo AI', code: 'OLED77C6', w: 1711.0, h: 982.0, d: 47.0, vesa: [300, 200], look: 'bump',
        note: '가로는 판매처 표에 1771로 적혀 있으나 오타로 보고 1711로 넣었습니다 (77인치 화면 가로가 약 1705)' },
      { id: 'lg83', brand: 'LG', inch: 83, name: '올레드 evo AI', code: 'OLED83C6', w: 1842.0, h: 1055.0, d: 53.0, vesa: [400, 400], look: 'bump' },
      { id: 'lg86', brand: 'LG', inch: 86, name: 'QNED evo AI', code: '86QNED86B', w: 1928.0, h: 1108.0, d: 31.0, vesa: [600, 400], look: 'slab' }
    ].freeze

    GUIDE = {
      '삼성' => ['통풍을 위해 TV 위·아래·옆을 10cm 이상 띄울 것 (삼성 지원 안내)', '슬림핏 벽걸이는 벽과 TV 사이 최소 19.5mm', '무타공 솔루션은 콘크리트 벽에만, 조건에 맞는 전원 콘센트가 있어야 함'],
      'LG' => ['벽면 재질·강도와 타공 가능 여부를 먼저 확인', '무타공(TV 링크) 설치는 화면 대각선 125~217cm 제품 대상', '콘센트가 바닥에서 35cm 미만이거나 가로형 2구면 무타공 설치가 안 될 수 있음']
    }.freeze

    COL = { screen: [10, 10, 12], glass: [9, 9, 11], rim: [128, 130, 134], bezel: [26, 27, 30], body: [34, 35, 38], back: [52, 53, 57], nub: [48, 49, 53], led: [200, 60, 50], mount: [70, 72, 76] }.freeze
    NAMES = { screen: '화면 (꺼짐)', glass: '유리', rim: '금속 테 Steel', bezel: '테두리', body: '몸통', back: '뒤 함', nub: '수신부', led: '전원 표시등', mount: '벽걸이 브라켓' }.freeze
    SCREEN_FILE = File.join(File.dirname(__FILE__), 'tv_screen.jpg') unless defined?(SCREEN_FILE)

    def self.find(id)
      LIST.find { |f| f[:id] == id.to_s } || LIST.find { |f| f[:id] == 'lg65' }
    end

    def self.pick
      find(Sketchup.read_default(DICT, 'tv_fam', 'lg65'))
    end

    def self.full_name(f)
      "#{f[:brand]} #{f[:name]} #{f[:code]} #{f[:inch]}인치"
    end

    def self.box(o, m, x0, x1, y0, y1, z0, z1)
      pt = [[x0, y0, z0], [x1, y0, z0], [x1, y1, z0], [x0, y1, z0], [x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]]
      [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]].each { |q| o << [m, q.map { |i| pt[i] }] }
    end

    # 화면(그림이 나오는 자리)의 네 귀퉁이 [왼아래, 오른아래, 오른위, 왼위]
    def self.picture(f)
      hw = f[:w] / 2.0; hh = f[:h] / 2.0; yf = -GAP - f[:d]
      lg = f[:brand] == 'LG'
      if f[:look] == 'bump' then sd = 9.0; tp = 9.0; bt = 11.0        # 올레드: 유리가 끝까지 가고 그림 둘레에 검은 띠
      else sd = lg ? 9.0 : 8.0; tp = sd; bt = lg ? 15.0 : 12.0         # LCD: 검은 테두리
      end
      [[-hw + sd, yf - 0.6, -hh + bt], [hw - sd, yf - 0.6, -hh + bt], [hw - sd, yf - 0.6, hh - tp], [-hw + sd, yf - 0.6, hh - tp]]
    end

    # 모형: 원점 = 화면 가운데가 벽에 닿는 자리. x = 오른쪽, z = 위, 앞 = -y. 면 [재질, [[x,y,z],...]]. 화면 그림 면은 picture 로 따로 만든다
    def self.shape(f)
      hw = f[:w] / 2.0; hh = f[:h] / 2.0; yb = -GAP; yf = -GAP - f[:d]
      lg = f[:brand] == 'LG'
      o = []
      if f[:look] == 'bump'
        tp = 5.0                                           # 위쪽 얇은 패널: 옆은 금속 테, 앞은 유리
        box(o, :rim, -hw, hw, yf, yf + tp, -hh, hh)
        o << [:glass, [[-hw + 1.2, yf - 0.3, -hh + 1.2], [hw - 1.2, yf - 0.3, -hh + 1.2], [hw - 1.2, yf - 0.3, hh - 1.2], [-hw + 1.2, yf - 0.3, hh - 1.2]]]
        # 뒤 함: 가로 68%, 아래에서 60% 높이. 뒤로 갈수록 14mm 씩 좁아진다
        bx = hw * 0.68; z0 = -hh + 6.0; z1 = -hh + f[:h] * 0.60; c = 14.0
        a = [[-bx, z0], [bx, z0], [bx, z1], [-bx, z1]]; b = [[-bx + c, z0 + c * 0.4], [bx - c, z0 + c * 0.4], [bx - c, z1 - c], [-bx + c, z1 - c]]
        4.times { |i| j = (i + 1) % 4; o << [:back, [[a[i][0], yf + tp, a[i][1]], [a[j][0], yf + tp, a[j][1]], [b[j][0], yb, b[j][1]], [b[i][0], yb, b[i][1]]]] }
        o << [:back, b.map { |x, z| [x, yb, z] }]
      else
        # 앞 3mm 는 금속 테, 그 뒤 몸통은 가장자리가 6mm 들어가 있다 (옆에서 보면 얇아 보이게)
        box(o, :rim, -hw, hw, yf, yf + 3.0, -hh, hh)
        box(o, :body, -hw + 6.0, hw - 6.0, yf + 3.0, yb, -hh + 6.0, hh - 6.0)
        o << [:bezel, [[-hw + 1.0, yf - 0.3, -hh + 1.0], [hw - 1.0, yf - 0.3, -hh + 1.0], [hw - 1.0, yf - 0.3, hh - 1.0], [-hw + 1.0, yf - 0.3, hh - 1.0]]]
      end
      # 아래 가운데 수신부 (작은 판 + 전원 표시등)
      nw = lg ? 28.0 : 17.0; nh = lg ? 9.0 : 7.0
      box(o, :nub, -nw, nw, yf + 0.5, yf + (f[:look] == 'bump' ? 5.0 : 10.0), -hh - nh, -hh)
      o << [:led, [[-2.0, yf + 0.2, -hh - nh / 2 - 1.0], [2.0, yf + 0.2, -hh - nh / 2 - 1.0], [2.0, yf + 0.2, -hh - nh / 2 + 1.0], [-2.0, yf + 0.2, -hh - nh / 2 + 1.0]]]
      # 벽걸이 브라켓 (TV 뒤에 가려지므로 단순한 판)
      vw = f[:vesa][0] / 2.0 + 40.0; vh = f[:vesa][1] / 2.0 + 40.0
      box(o, :mount, -vw, vw, yb, 0.0, -vh, vh)
      o
    end

    module Build
      def self.mat(model, key)
        name = "다빈_TV_#{NAMES[key]}"
        m = model.materials[name]
        unless m
          m = model.materials.add(name)
          m.color = Sketchup::Color.new(*COL[key])
        end
        m
      end

      def self.definition(model, f)
        d, fresh = DabinAppliance::Builder.take(model, Tv.full_name(f), 7)
        return d unless fresh
        Tv.shape(f).group_by { |m, _| m }.each do |mk, list|
          mesh = Geom::PolygonMesh.new
          list.each { |_, q| mesh.add_polygon(q.map { |x, y, z| Geom::Point3d.new(x * MM, y * MM, z * MM) }) }
          m = mat(model, mk)
          d.entities.add_faces_from_mesh(mesh, 0, m, m)
        end
        # 화면: 그림 없이 꺼진 화면(검은 면)으로 둔다
        sm = mat(model, :screen)
        pts = Tv.picture(f).map { |x, y, z| Geom::Point3d.new(x * MM, y * MM, z * MM) }
        fc = d.entities.add_face(pts)
        if fc
          fc.material = sm
          fc.back_material = sm
          if sm.texture
            uv = [[0, 0], [1, 0], [1, 1], [0, 1]].map { |u, v| Geom::Point3d.new(u, v, 0) }
            map = pts.zip(uv).flatten
            fc.position_material(sm, map, true)
            fc.position_material(sm, map, false)
          end
        end
        d.set_attribute(DICT, 'item', 'tv')
        d
      end
    end

    # 벽을 클릭해 거는 도구
    class Tool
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
        @f = Tv.pick
        help
      end

      def help
        Sketchup.status_text = "#{Tv.full_name(@f)}: 벽에 마우스를 올리고 클릭하세요. 숫자는 TV 끝에서 벽 끝까지 거리 (10mm 단위로 붙고, 좌우가 비슷하면 가운데로 붙음). Esc = 끝내기"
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

      def find(view)
        fc = @ip.face
        return nil unless fc
        tr = @ip.transformation
        n = fc.normal.transform(tr)
        return nil if n.length.to_f <= 0
        n.normalize!
        return nil if n.z.abs > 0.2           # 세워진 벽만
        n.z = 0
        n.normalize!
        pt = @ip.position
        n.reverse! if (view.camera.eye - pt) % n < 0       # 보는 사람 쪽이 앞
        ya = n.reverse
        xa = ya * Z_AXIS
        loopw = fc.outer_loop.vertices.map { |v| v.position.transform(tr) }
        pt = pt.project_to_plane([loopw[0], n])
        f = @f
        hw = f[:w] / 2.0; hh = f[:h] / 2.0
        loop2d = lambda { |o| loopw.map { |q| w = q - o; [(w % xa) / MM, (w % Z_AXIS) / MM] } }
        ds = lambda { |l2|
          { l: Cook.ray(l2, -hw, 0.0, -1.0, 0.0), r: Cook.ray(l2, hw, 0.0, 1.0, 0.0), t: Cook.ray(l2, 0.0, hh, 0.0, 1.0), b: Cook.ray(l2, 0.0, -hh, 0.0, -1.0) }
        }
        d = ds.call(loop2d.call(pt))
        du = 0.0; dv = 0.0
        if d[:l] && d[:r] && (d[:l] - d[:r]).abs <= 40.0 then du = (d[:r] - d[:l]) / 2.0
        elsif d[:l] then du = (d[:l] / 10.0).round * 10.0 - d[:l]
        end
        dv = d[:b] - (d[:b] / 10.0).round * 10.0 if d[:b]
        pt = pt.offset(xa, du * MM) if du.abs > 0.001
        pt = pt.offset(Z_AXIS, -dv * MM) if dv.abs > 0.001
        d = ds.call(loop2d.call(pt))
        { tr: Geom::Transformation.axes(pt, xa, ya, Z_AXIS), ds: d }
      rescue StandardError => e
        DabinAppliance.log("TV 자리 찾기 오류: #{e.class}: #{e.message}")
        nil
      end

      def onMouseMove(_flags, x, y, view)
        @ip.pick(view, x, y)
        @hit = find(view)
        view.invalidate
      end

      def getExtents
        bb = Geom::BoundingBox.new
        [[-6000, -300, -3000], [6000, 100, 3000]].each { |q| bb.add(Geom::Point3d.new(q[0] * MM, q[1] * MM, q[2] * MM).transform(@hit[:tr])) } if @hit
        bb
      end

      def text(view, pt, str, col)
        sc = view.screen_coords(pt)
        begin
          view.draw_text(Geom::Point3d.new(sc.x + 6, sc.y - 8, 0), str, color: col, size: 12, bold: true)
        rescue StandardError
          view.draw_text(Geom::Point3d.new(sc.x + 6, sc.y - 8, 0), str)
        end
      end

      # 미리보기: 화면(짙은 면) · 테두리(파랑) · 아래 수신부(주황 = 아래쪽 표시) · 벽 끝까지 거리(초록) · 삼성은 통풍 10cm(초록 점선)
      def draw(view)
        @ip.draw(view) if @ip && @ip.display?
        return unless @hit
        f = @f
        hw = f[:w] / 2.0; hh = f[:h] / 2.0; yf = -GAP - f[:d]
        at = lambda { |x, y, z| Geom::Point3d.new(x * MM, y * MM, z * MM).transform(@hit[:tr]) }
        rect = lambda { |a, b, y| [[-a, -b], [a, -b], [a, b], [-a, b]].map { |x, z| at.call(x, y, z) } }
        blue = Sketchup::Color.new(30, 90, 200); orange = Sketchup::Color.new(240, 120, 20); green = Sketchup::Color.new(20, 140, 70)
        view.line_stipple = ''
        view.drawing_color = Sketchup::Color.new(16, 17, 20, 215)
        view.draw(GL_POLYGON, rect.call(hw, hh, yf))
        view.line_width = 2
        view.drawing_color = blue
        view.draw(GL_LINE_LOOP, rect.call(hw, hh, yf))
        view.draw(GL_LINE_LOOP, rect.call(hw, hh, -1.0))
        [[-hw, -hh], [hw, -hh], [hw, hh], [-hw, hh]].each { |x, z| view.draw(GL_LINES, [at.call(x, yf, z), at.call(x, -1.0, z)]) }
        view.line_width = 5
        view.drawing_color = orange
        view.draw(GL_LINES, [at.call(-60.0, yf - 1.0, -hh + 8.0), at.call(60.0, yf - 1.0, -hh + 8.0)])
        text(view, at.call(60.0, yf - 1.0, -hh + 8.0), '아래', orange)
        if f[:brand] == '삼성'
          view.line_width = 1
          view.line_stipple = '-'
          view.drawing_color = green
          view.draw(GL_LINE_LOOP, rect.call(hw + 100.0, hh + 100.0, -1.0))
          view.line_stipple = ''
          text(view, at.call(-hw - 100.0, -1.0, hh + 100.0), '통풍 10cm', green)
        end
        ds = @hit[:ds]
        [[:l, -hw, 0.0, -1.0, 0.0, '좌'], [:r, hw, 0.0, 1.0, 0.0, '우'], [:t, 0.0, hh, 0.0, 1.0, '위'], [:b, 0.0, -hh, 0.0, -1.0, '아래']].each do |k, sx, sz, dx, dz, nm|
          v = ds[k]
          next unless v && v > 0.5 && v < 20000
          view.line_width = 2
          view.drawing_color = green
          view.draw(GL_LINES, [at.call(sx, -1.0, sz), at.call(sx + dx * v, -1.0, sz + dz * v)])
          text(view, at.call(sx + dx * v / 2.0, -1.0, sz + dz * v / 2.0), "#{nm} #{v.round}", green)
        end
        text(view, at.call(0.0, yf - 1.0, 0.0), ds[:b] ? "화면 중심 높이 #{(ds[:b] + hh).round}" : '', Sketchup::Color.new(235, 235, 235))
        text(view, at.call(-hw, yf, hh), "#{f[:inch]}인치 #{f[:w].round} × #{f[:h].round}" + (ds[:l] && ds[:r] && (ds[:l] - ds[:r]).abs < 0.6 ? ' · 좌우 가운데' : ''), blue)
      rescue StandardError => e
        DabinAppliance.log("TV 미리보기 오류: #{e.class}: #{e.message}")
      end

      def onLButtonDown(_flags, x, y, view)
        @ip.pick(view, x, y)
        @hit = find(view)
        return unless @hit
        model = Sketchup.active_model
        model.start_operation('벽걸이 TV 넣기', true)
        begin
          d = Build.definition(model, @f)
          inst = model.active_entities.add_instance(d, model.edit_transform.inverse * @hit[:tr])
          inst.set_attribute(DICT, 'item', 'tv')
          model.commit_operation
          Sketchup.status_text = "#{Tv.full_name(@f)}: 걸었습니다. 계속 클릭하면 더 넣습니다. Esc = 끝내기"
        rescue StandardError => e
          model.abort_operation
          DabinAppliance.log("TV 넣기 오류: #{e.class}: #{e.message} | #{(e.backtrace || []).first(4).join(' | ')}")
          UI.messagebox("TV를 넣지 못했습니다.\n#{e.message}")
        end
        @hit = nil
        view.invalidate
      end
    end

    module Panel
      def self.icon_data
        pth = File.join(File.dirname(__FILE__), 'icon.png')
        return '' unless File.exist?(pth)
        'data:image/png;base64,' + [File.binread(pth)].pack('m0')
      end

      def self.html
        rows = LIST.map { |f| pc = Tv.picture(f); f.merge(full: Tv.full_name(f), px0: pc[0][0], px1: pc[1][0], pz0: pc[0][2], pz1: pc[2][2]) }.to_json
        shot = File.exist?(SCREEN_FILE) ? 'data:image/jpeg;base64,' + [File.binread(SCREEN_FILE)].pack('m0') : ''
        <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;background:#eef1f5;color:#1f2733;user-select:none;display:flex;flex-direction:column}
.head{display:flex;align-items:center;gap:10px;padding:10px 16px;background:#fff;border-bottom:1px solid #dde2ea}
.head img{width:28px;height:28px}
.head b{font-size:15px;white-space:nowrap}
.head span{font-size:12px;color:#7a8494;margin-left:auto;white-space:nowrap}
.kind{display:flex;background:#e3e7ee;border-radius:9px;padding:3px;gap:3px;margin-left:8px}
.kind button{border:0;background:transparent;border-radius:7px;padding:6px 14px;font-size:13px;font-family:inherit;color:#4a5564;cursor:pointer;white-space:nowrap}
.kind button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.wrap{flex:1;display:flex;gap:14px;padding:12px 16px 0;min-height:0}
.left{width:320px;display:flex;flex-direction:column;min-height:0}
.right{flex:1;display:flex;flex-direction:column;min-height:0;overflow-y:auto}
.seg{display:flex;background:#e3e7ee;border-radius:8px;padding:3px;gap:3px}
.seg button{flex:1;border:0;background:transparent;border-radius:6px;padding:5px 0;font-size:12px;font-family:inherit;color:#4a5564;cursor:pointer}
.seg button.on{background:#fff;color:#1857c2;font-weight:bold;box-shadow:0 1px 2px rgba(20,40,80,.18)}
.grid{flex:1;overflow-y:auto;display:grid;grid-template-columns:1fr 1fr;gap:8px;align-content:start;padding:8px 4px 8px 2px}
.card{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:8px 6px 7px;cursor:pointer;text-align:center}
.card:hover{border-color:#1f64d6}
.card.on{border:2px solid #1f64d6;background:#eef4ff}
.card svg{display:block;margin:0 auto}
.card b{display:block;font-size:15px;margin-top:3px}
.card span{display:block;font-size:11px;color:#7a8494}
.view{background:#fff;border:1px solid #dde2ea;border-radius:12px;text-align:center;padding-bottom:6px}
.cap{font-size:12px;color:#7a8494;margin:7px 0 0}
#guide{font-size:12.5px;color:#4a5564;line-height:1.65;padding:6px 14px 4px;text-align:left}
#guide li{margin-left:16px}
.foot{display:flex;justify-content:flex-end;gap:8px;padding:10px 16px}
.foot button{border:1px solid #cfd6e0;background:#fff;border-radius:9px;padding:9px 24px;font-size:14px;font-family:inherit;cursor:pointer}
.foot button.ok{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}
</style></head><body>
<div class="head"><img src="#{icon_data}"><b>가전</b>#{DabinAppliance.kind_bar('tv')}<span>고르기 → 확인 → 벽 클릭</span></div>
<div class="wrap">
  <div class="left">
    <div class="seg" id="brand"></div>
    <div class="grid" id="grid"></div>
  </div>
  <div class="right">
    <div class="view">
      <div class="cap">앞에서 본 모양 (빨간 점 = 뒤쪽 벽걸이 나사 자리 VESA)</div>
      <svg id="front" width="470" height="290" viewBox="0 0 470 290"></svg>
      <div class="cap">옆에서 본 모양 (왼쪽이 벽)</div>
      <svg id="side" width="470" height="170" viewBox="0 0 470 170"></svg>
      <div id="guide"></div>
    </div>
  </div>
</div>
<div class="foot"><button onclick="sketchup.cancel()">닫기</button><button class="ok" onclick="sketchup.apply(sel)">확인</button></div>
<script>
var SHOT='#{shot}',ROWS=#{rows},GUIDE=#{GUIDE.to_json},GAP=#{GAP},sel='#{Tv.pick[:id]}',brand='';
function el(i){return document.getElementById(i);}
function cur(){for(var i=0;i<ROWS.length;i++)if(ROWS[i].id==sel)return ROWS[i];return ROWS[0];}
function tv(a,k,cx,cy,plain){var w=a.w*k,h=a.h*k,px=cx+a.px0*k,py=cy-a.pz1*k,pw=(a.px1-a.px0)*k,ph=(a.pz1-a.pz0)*k;
  return '<rect x="'+(cx-w/2)+'" y="'+(cy-h/2)+'" width="'+w+'" height="'+h+'" fill="#808286"/><rect x="'+(cx-w/2+Math.max(1.2*k,0.6))+'" y="'+(cy-h/2+Math.max(1.2*k,0.6))+'" width="'+(w-Math.max(2.4*k,1.2))+'" height="'+(h-Math.max(2.4*k,1.2))+'" fill="#09090b"/>'+
    (SHOT&&!plain?'<image href="'+SHOT+'" x="'+px+'" y="'+py+'" width="'+pw+'" height="'+ph+'" preserveAspectRatio="none"/>':'<rect x="'+px+'" y="'+py+'" width="'+pw+'" height="'+ph+'" fill="#28467f"/>')+
    '<rect x="'+(cx-(a.brand=='LG'?28:17)*k)+'" y="'+(cy+h/2)+'" width="'+((a.brand=='LG'?56:34)*k)+'" height="'+Math.max((a.brand=='LG'?9:7)*k,1.5)+'" fill="#303135"/>';}
function grid(){var b='';['삼성','LG'].forEach(function(n){b+='<button class="'+(n==brand?'on':'')+'" data-k="'+n+'">'+n+'</button>';});el('brand').innerHTML=b;
  Array.prototype.forEach.call(el('brand').children,function(x){x.onclick=function(){var old=cur().inch;brand=x.getAttribute('data-k');var f=ROWS.filter(function(r){return r.brand==brand;});
    f.sort(function(p,q){return Math.abs(p.inch-old)-Math.abs(q.inch-old);});if(f.length)sel=f[0].id;render();};});
  var h='';ROWS.filter(function(r){return r.brand==brand;}).forEach(function(r){
    h+='<div class="card'+(r.id==sel?' on':'')+'" data-id="'+r.id+'"><svg width="140" height="62" viewBox="0 0 140 62">'+tv(r,0.052,70,30)+'</svg><b>'+r.inch+'인치</b><span>'+r.name+'</span><span>'+r.w+' × '+r.h+' × '+r.d+'</span></div>';});
  el('grid').innerHTML=h;Array.prototype.forEach.call(el('grid').children,function(c){c.onclick=function(){sel=c.getAttribute('data-id');render();};});}
function render(){var a=cur();brand=a.brand;grid();
  var blu='#1f64d6',red='#e0563f',grn='#17844f',k=Math.min(380/a.w,205/a.h),cx=225,cy=128,o='';
  o+='<rect x="0" y="0" width="470" height="290" fill="#eceef2"/>';
  if(a.brand=='삼성'){o+='<rect x="'+(cx-a.w*k/2-100*k)+'" y="'+(cy-a.h*k/2-100*k)+'" width="'+((a.w+200)*k)+'" height="'+((a.h+200)*k)+'" fill="none" stroke="'+grn+'" stroke-width="1.2" stroke-dasharray="6 4"/><text x="'+(cx-a.w*k/2-100*k+4)+'" y="'+(cy-a.h*k/2-100*k+13)+'" font-size="11" font-weight="bold" fill="'+grn+'">통풍 10cm</text>';}
  o+=tv(a,k,cx,cy);
  [[-1,-1],[1,-1],[1,1],[-1,1]].forEach(function(q){o+='<circle cx="'+(cx+q[0]*a.vesa[0]*k/2)+'" cy="'+(cy+q[1]*a.vesa[1]*k/2)+'" r="3.5" fill="'+red+'" stroke="#fff" stroke-width="1"/>';});
  var by=cy+a.h*k/2+22;
  o+='<line x1="'+(cx-a.w*k/2)+'" y1="'+by+'" x2="'+(cx+a.w*k/2)+'" y2="'+by+'" stroke="'+blu+'" stroke-width="1.2"/><text x="'+cx+'" y="'+(by+16)+'" font-size="12" font-weight="bold" fill="'+blu+'" text-anchor="middle">가로 '+a.w+'</text>';
  var rx=cx+a.w*k/2+14;
  o+='<line x1="'+rx+'" y1="'+(cy-a.h*k/2)+'" x2="'+rx+'" y2="'+(cy+a.h*k/2)+'" stroke="'+blu+'" stroke-width="1.2"/><text x="'+(rx+6)+'" y="'+(cy+4)+'" font-size="12" font-weight="bold" fill="'+blu+'">'+a.h+'</text>';
  el('front').innerHTML=o;
  // 옆모습 (두께는 4배로 키워 그림)
  var ks=Math.min(140/a.h,0.16),kd=ks*4,wx=150,top=14,s='';
  s+='<rect x="0" y="0" width="470" height="170" fill="#eceef2"/><rect x="'+(wx-26)+'" y="0" width="26" height="170" fill="#b9bec7"/><text x="'+(wx-22)+'" y="164" font-size="10" fill="#fff">벽</text>';
  var x0=wx+GAP*kd,hh=a.h*ks;
  s+='<rect x="'+wx+'" y="'+(top+hh*0.5-22)+'" width="'+(GAP*kd)+'" height="44" fill="#46484c"/>';
  if(a.look=='bump'){s+='<rect x="'+(x0+(a.d-5)*kd)+'" y="'+top+'" width="'+(5*kd)+'" height="'+hh+'" fill="#2c2d31"/><path d="M'+(x0+(a.d-5)*kd)+' '+(top+hh*0.40)+' L'+x0+' '+(top+hh*0.40+14*ks*4)+' L'+x0+' '+(top+hh-8)+' L'+(x0+(a.d-5)*kd)+' '+(top+hh-3)+' Z" fill="#343539"/>';}
  else{s+='<rect x="'+x0+'" y="'+top+'" width="'+(a.d*kd)+'" height="'+hh+'" fill="#2c2d31"/>';}
  var tx=x0+a.d*kd+16;
  s+='<text x="'+tx+'" y="'+(top+22)+'" font-size="12" font-weight="bold" fill="'+blu+'">TV 두께 '+a.d+'</text><text x="'+tx+'" y="'+(top+42)+'" font-size="12" fill="#4a5564">벽에서 '+GAP+' 띄움 → 벽에서 화면까지 '+(Math.round((GAP+a.d)*10)/10)+'</text><text x="'+tx+'" y="'+(top+62)+'" font-size="11" fill="#8a93a1">(그림의 두께는 4배로 키웠습니다)</text>';
  el('side').innerHTML=s;
  var g='<b style="color:'+blu+'">'+a.full+'</b> · '+a.w+' × '+a.h+' × '+a.d+' (스탠드 제외) · VESA '+a.vesa[0]+' × '+a.vesa[1]+'<br>';
  (GUIDE[a.brand]||[]).forEach(function(t){g+='<li>'+t+'</li>';});
  g+='<li>설치 높이는 제조사가 정해 둔 숫자가 없습니다 (화면 중심과 보는 자리를 보고 정하라고만 안내). 넣을 때 화면 중심 높이가 표시됩니다</li>';
  if(a.note)g+='<li style="color:#b5531a">'+a.note+'</li>';
  g+='<span style="color:#8a93a1">넣을 때: 벽을 클릭하면 걸립니다 (아무것도 뚫지 않음). 10mm 단위로 붙고, 좌우가 비슷하면 가운데로 붙습니다.</span>';
  el('guide').innerHTML=g;}
render();
</script></body></html>
        HTML
      end

      def self.show
        @dlg.close if @dlg && @dlg.visible?
        @dlg = UI::HtmlDialog.new(dialog_title: '가전', preferences_key: 'DabinApplianceTv1',
                                  width: 860, height: 800, resizable: true, style: UI::HtmlDialog::STYLE_UTILITY)
        dlg = @dlg
        dlg.add_action_callback('apply') do |_ctx, fam|
          Sketchup.write_default(DICT, 'tv_fam', Tv.find(fam)[:id])
          Sketchup.focus if Sketchup.respond_to?(:focus)          # 확인을 눌러도 창은 닫지 않는다 (넣을 때마다 다시 열지 않게)
          Sketchup.active_model.select_tool(Tool.new)
        end
        dlg.add_action_callback('kind') { |_ctx, k| dlg.close; DabinAppliance.open_kind(k) }
        dlg.add_action_callback('cancel') { |_ctx| dlg.close }
        dlg.set_html(html)
        dlg.center
        dlg.show
      end
    end

    def self.start
      Panel.show
    rescue StandardError => e
      DabinAppliance.log("TV 설정창 오류: #{e.class}: #{e.message}")
      UI.messagebox("설정창을 열지 못했습니다.\n#{e.message}")
    end
  end
end

# encoding: UTF-8
require 'sketchup.rb'
require File.join(__dir__, 'geometry')
module Dabin
  module TileFinish
    extend self
    G=Geometry
    PREF='DABIN_TileFinish_v1'
    DEFAULTS={floor:20.0,wall:10.0,height:0.0,click:'즉시 생성',miter:'사용',floor_join:'사용',base_mode:'자동 감지'}
    def settings
      DEFAULTS.each_with_object({}) { |(k,v),h| h[k]=Sketchup.read_default(PREF,k.to_s,v) }
    end
    def options
      s=settings
      labels=['바닥 두께 (mm)','벽 두께 (mm)','벽 마감 높이 (mm, 0 = 전체)','일반 클릭 방식','벽 코너 자동 맞춤','바닥 위에서 벽 시작','벽 시작 높이 기준']
      values=[s[:floor],s[:wall],s[:height],s[:click],s[:miter],s[:floor_join],s[:base_mode]]
      r=UI.inputbox(labels,values,['','','','즉시 생성|선택 후 생성','사용|미사용','사용|미사용','자동 감지|원본 면 전체'],'타일 마감 설정')
      return false unless r
      begin
        f,w,h=r[0,3].map { |v| Float(v) }
        raise ArgumentError unless [f,w,h].all?(&:finite?) && f>=1 && f<=500 && w>=1 && w<=500 && h>=0 && h<=100000
      rescue ArgumentError,TypeError
        UI.messagebox('두께는 1~500mm, 높이는 0~100000mm 숫자로 입력해 주세요.')
        return false
      end
      DEFAULTS.keys.zip([f,w,h,*r[3,4]]).each { |k,v| Sketchup.write_default(PREF,k.to_s,v) }
      true
    end
    def finish_master?(g)
      g.is_a?(Sketchup::Group) && g.valid? && g.get_attribute(PREF,'generated',false) &&
        (g.get_attribute(PREF,'assembly',false) || g.name=='DABIN 타일 마감')
    end
    def mark_master(g)
      g.name='타일·젠다이 마감'
      g.set_attribute(PREF,'generated',true)
      g.set_attribute(PREF,'assembly',true)
      # 타일을 만들면 바로 '타일' 태그가 붙는다 (꺼 둔 상태였으면 새로 만든 것이 보이게 다시 켠다)
      begin
        tag=tile_tag(g.model)
        g.layer=tag unless g.layer==tag
        tag.visible=true unless tag.visible?
        # 예전에 만들어 둔 타일 묶음도 같은 태그로 모으고, 이름 앞의 옛 표시를 뗀다
        finish_groups(g.model).each do |q|
          q.layer=tag unless q.layer==tag
          q.set_attribute(PREF,'assembly',true) if q.name=='DABIN 타일 마감'
          q.name=q.name.sub(/\ADABIN\s+/,'') if q.name=~/\ADABIN\s+/
        end
      rescue StandardError
        nil
      end
      g
    end
    # '타일' 태그. 없으면 만든다 (예전 이름 '타일 마감' 태그가 있으면 그 이름을 '타일'로 바꿔 쓴다)
    def tile_tag(m)
      l=m.layers[TAG]
      return l if l
      old=m.layers[OLD_TAG]
      if old
        old.name=TAG
        return old
      end
      m.layers.add(TAG)
    end
    # 타일·젠다이 마감 켜기/끄기: 만든 마감 그룹들에 '타일 마감' 태그를 붙이고 그 태그를 켜고 끈다
    remove_const(:TAG) if defined?(TAG) && TAG!='타일'
    TAG='타일' unless defined?(TAG)
    OLD_TAG='타일 마감' unless defined?(OLD_TAG)
    def finish_groups(m)
      m.entities.grep(Sketchup::Group).select { |g| g.valid? && g.get_attribute(PREF,'generated',false) }
    end
    def finish_visible?
      l=Sketchup.active_model.layers[TAG] || Sketchup.active_model.layers[OLD_TAG]
      l.nil? || l.visible?
    end
    def toggle_visible
      m=Sketchup.active_model
      groups=finish_groups(m)
      if groups.empty?
        UI.beep; Sketchup.status_text='아직 만든 타일·젠다이 마감이 없습니다.'
        return
      end
      started=false
      begin
        m.start_operation('타일 마감 켜기/끄기',true); started=true
        tag=tile_tag(m)
        # 하나라도 보이는 상태면 이번에는 끈다 (새로 만든 마감은 아직 태그가 없어 보이는 상태다)
        on=groups.any? { |g| g.layer!=tag || tag.visible? }
        groups.each { |g| g.layer=tag unless g.layer==tag }
        if on && m.active_layer==tag
          m.commit_operation; started=false
          UI.beep; Sketchup.status_text="'#{TAG}' 태그가 지금 그리는 태그로 잡혀 있어 끌 수 없습니다."
          return
        end
        tag.visible=!on
        m.commit_operation; started=false
        Sketchup.status_text="타일·젠다이 마감 #{on ? '끔' : '켬'}"
      rescue StandardError=>e
        m.abort_operation if started; UI.messagebox("켜기/끄기 실패: #{e.message}")
      end
    end
    def merge_finish_groups
      m=Sketchup.active_model
      return UI.messagebox('그룹 편집을 종료하세요.') if m.active_path
      selected=m.selection.to_a
      return UI.messagebox('선택 도구로 같은 욕실의 타일 그룹과 젠다이 그룹만 Shift로 선택하세요.') unless selected.size>=2 && selected.all? { |g| g.is_a?(Sketchup::Group) && g.valid? && !g.locked? && g.get_attribute(PREF,'generated',false) && m.entities.to_a.include?(g) }
      started=false
      begin
        m.start_operation('마감 그룹 통합',true); started=true
        master=mark_master(m.entities.add_group(selected))
        m.commit_operation; started=false
        m.selection.clear; m.selection.add(master)
      rescue StandardError=>e
        m.abort_operation if started; UI.messagebox("그룹 통합 실패: #{e.message}")
      end
    end
    def start
      m=Sketchup.active_model
      if m.active_path
        UI.messagebox('그룹 편집을 종료한 뒤 실행해 주세요. 그룹 내부 면도 바깥에서 직접 클릭할 수 있습니다.')
        return
      end
      m.select_tool(FinishTool.new)
    end
    # 화면 아래 가운데에 뜨는 값 막대: [이름  −  값  +]. 숫자를 치고 Enter 를 눌러도 값이 바뀐다
    module Bar
      W=330; H=42; BTN=44
      def self.box(view)
        [(view.vpwidth-W)/2.0, view.vpheight-H-46.0]
      end
      def self.hit(view,x,y)
        x0,y0=box(view)
        return nil if x<x0 || x>x0+W || y<y0 || y>y0+H
        return :plus if x>x0+W-BTN
        return :minus if x>x0+W-BTN*2-78 && x<x0+W-BTN-78
        :bar
      end
      def self.quad(x,y,w,h)
        [Geom::Point3d.new(x,y,0),Geom::Point3d.new(x+w,y,0),Geom::Point3d.new(x+w,y+h,0),Geom::Point3d.new(x,y+h,0)]
      end
      def self.draw(view,title,value)
        x0,y0=box(view)
        view.line_stipple=''
        view.drawing_color=Sketchup::Color.new(58,60,70,235)
        view.draw2d(GL_QUADS,quad(x0,y0,W,H))
        bm=x0+W-BTN*2-78; bp=x0+W-BTN
        view.drawing_color=Sketchup::Color.new(30,130,200,255)
        view.draw2d(GL_QUADS,quad(bm+4,y0+5,BTN-8,H-10))
        view.draw2d(GL_QUADS,quad(bp+4,y0+5,BTN-8,H-10))
        view.drawing_color=Sketchup::Color.new(255,255,255,255)
        view.draw2d(GL_QUADS,quad(bm+BTN,y0+6,78,H-12))
        white=Sketchup::Color.new(255,255,255)
        view.draw_text(Geom::Point3d.new(x0+14,y0+11,0),title,{size:12,bold:true,color:white})
        view.draw_text(Geom::Point3d.new(bm+BTN/2.0,y0+7,0),'−',{size:15,bold:true,color:white,align:TextAlignCenter})
        view.draw_text(Geom::Point3d.new(bp+BTN/2.0,y0+7,0),'+',{size:15,bold:true,color:white,align:TextAlignCenter})
        view.draw_text(Geom::Point3d.new(bm+BTN+39,y0+10,0),value.to_s,{size:13,bold:true,color:Sketchup::Color.new(20,20,30),align:TextAlignCenter})
      rescue StandardError
        nil
      end
    end
    class FinishTool
      # 실행 중 마우스: 기본 화살표 + 오른쪽 아래 이 루비 아이콘
      def cursor_file; 'tile_cursor.png'; end
      def onSetCursor
        h = self.class.instance_variable_get(:@dabin_cur) || self.class.instance_variable_set(:@dabin_cur, {})
        f = cursor_file
        unless h.key?(f)
          ic = File.join(File.dirname(__FILE__), f)
          h[f] = File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : false
        end
        UI.set_cursor(h[f]) if h[f]
      end
      def initialize
        @picked={}; @hover=nil; @shift=false; @busy=false; @datum=nil; @datum_pick=false
      end
      def activate
        @model=Sketchup.active_model; @s=TileFinish.settings; status
        @model.active_view.invalidate      # 화면 아래 막대가 바로 보이게
      end
      def enableVCB?; true; end
      # 벽 마감 높이 (바닥 기준에서 위로, 0 = 벽 전체)
      def set_height(v,view)
        if v>=0 && v<=100000
          Sketchup.write_default(PREF,'height',v.to_f); @s=TileFinish.settings
        else
          UI.beep
        end
        status; view.invalidate
      end
      def onUserText(text,view)
        t=text.to_s.gsub(/[^0-9.]/,'')
        return UI.beep if t.empty?
        set_height(t.to_f,view)
      end
      def height_label
        @s[:height].to_f>0 ? @s[:height].to_f.round.to_s : '전체'
      end
      def deactivate(view); view.invalidate; end
      def resume(view); status; view.invalidate; end
      def status
        Sketchup.set_status_text("타일 | 클릭: #{@s[:click]} / Shift+바닥: 둘레 벽까지 한 번에 / Shift+벽: 추가·제외 / Enter 또는 우클릭: 생성 / B: 바닥 기준 지정 / R: 방향 반전 / Esc: 취소 | 선택 #{@picked.size}면#{@datum ? " | 기준 Z #{(@datum*25.4).round(1)}mm" : ""}#{@datum_pick ? " | 기준 바닥을 클릭하세요" : ""}",SB_PROMPT)
        Sketchup.vcb_label='벽 마감 높이'; Sketchup.vcb_value=height_label
      end
      def onCancel(reason,view)
        @picked.clear; @hover=nil; @shift=false; @datum=nil; @datum_pick=false; status; view.invalidate
      end
      def onMouseMove(flags,x,y,view)
        if Bar.hit(view,x,y)      # 높이 막대 위에서는 면을 잡지 않는다
          @hover=nil; view.tooltip='벽 마감 높이: − / + 는 100 씩, 숫자를 치고 Enter 로도 바뀝니다 (0 = 벽 전체)'; view.invalidate; return
        end
        @hover=pick(x,y,view)
        @shift=(flags & CONSTRAIN_MODIFIER_MASK)!=0
        if @hover && @hover[:kind]==:floor && @shift && !@datum_pick
          ws=walls_around(@hover)
          view.tooltip="바닥 + 둘레 벽 #{ws.size}면 (벽 높이 #{height_label}) | 클릭: 한 번에 만들기"
          view.invalidate
          return
        end
        if @hover
          kind=@hover[:kind]==:floor ? '바닥' : '벽'
          thickness=@hover[:kind]==:floor ? @s[:floor] : @s[:wall]
          view.tooltip=if @datum_pick
            @hover[:kind]==:floor ? '클릭: 이 바닥 높이를 기준으로 지정 (타일 생성 안 함)' : '수평 바닥면을 클릭하세요'
          elsif @hover[:kind]==:wall
            base=wall_datum(@hover,@picked.values.select { |v| v[:kind]==:floor })
            base ? "벽 #{thickness}mm | 시작 Z #{(base*25.4).round(1)}mm | B: 기준 지정" : '바닥 기준 미감지 | B: 기준 바닥 지정'
          else
            "#{kind} #{thickness}mm | Shift: 여러 면 선택"
          end
        else
          view.tooltip='수평 바닥 또는 수직 벽의 면을 클릭하세요.'
        end
        view.invalidate
      end
      def pick(x,y,view)
        ph=view.pick_helper; ph.do_pick(x,y,0)
        face=ph.picked_face
        return nil unless face.is_a?(Sketchup::Face) && face.valid?
        indices=(0...ph.count).select { |i| ph.leaf_at(i)==face }
        return nil if indices.empty?
        # For repeated instances, choose the actual nearest hit rather than an arbitrary definition.
        idx=indices.min_by { |i| ph.depth_at(i) }
        path=ph.path_at(idx)
        return nil if !@datum_pick && path.any? { |e| e.respond_to?(:get_attribute) && e.get_attribute(PREF,'generated',false) }
        tr=ph.transformation_at(idx)
        mesh=face.mesh(0)
        pts=mesh.points.map { |p| p.transform(tr).to_a.map(&:to_f) }
        polys=mesh.polygons.map { |poly| poly.map { |i| pts[i.abs-1] } }
        n=polys.lazy.map { |p| G.normal(p) }.find { |v| v }
        return nil unless n
        if n[2].abs>0.99999
          kind=:floor; n=[0.0,0.0,1.0]
        elsif n[2].abs<0.00001
          kind=:wall; n=G.unit([n[0],n[1],0.0])
          ray=view.pickray(x,y)[1].to_a
          n=G.mul(n,-1.0) if G.dot(n,ray)>0
        else
          return nil
        end
        hit=Geom.intersect_line_plane(view.pickray(x,y),[Geom::Point3d.new(polys[0][0]),Geom::Vector3d.new(n)])
        return nil unless hit
        p={root:path.first,id:path.map(&:entityID),face:face,polys:polys,kind:kind,normal:n,bounds:G.bounds(polys),hit:hit.to_a.map(&:to_f)}
        # 면의 진짜 테두리 (바깥 테두리가 맨 앞, 그 뒤는 구멍)
        p[:loops]=([face.outer_loop]+(face.loops-[face.outer_loop])).map { |l| l.vertices.map { |v| v.position.transform(tr).to_a.map(&:to_f) } }
        p[:auto_base]=detect_floor(p) if kind==:wall && @s[:base_mode]=='자동 감지' && !@datum_pick
        p
      rescue StandardError => e
        puts "타일 pick: #{e.message}"; nil
      end
      def onLButtonDown(flags,x,y,view)
        return if @busy
        bar=Bar.hit(view,x,y)
        if bar
          set_height([@s[:height].to_f+(bar==:plus ? 100.0 : -100.0),0.0].max,view) if bar!=:bar
          return
        end
        p=pick(x,y,view); return unless p
        if @datum_pick
          if p[:kind]!=:floor
            UI.beep; return
          end
          @datum=p[:bounds][0][2]; @datum_pick=false; @hover=nil
          status; view.invalidate; return
        end
        shift=@shift || (flags & CONSTRAIN_MODIFIER_MASK)!=0
        if shift && p[:kind]==:floor
          # Shift + 바닥 클릭: 바닥과 그 둘레 벽을 한 번에 만든다
          @picked.clear; @picked[p[:id]]=p
          walls_around(p).each { |w| @picked[w[:id]]=w }
          finish(view)
        elsif shift
          @picked.key?(p[:id]) ? @picked.delete(p[:id]) : @picked[p[:id]]=p
        elsif @picked.empty? && @s[:click]=='즉시 생성'
          @picked[p[:id]]=p; finish(view)
        else
          @picked.clear; @picked[p[:id]]=p
        end
        status; view.invalidate
      end
      def onKeyDown(key,repeat,flags,view)
        case key
        when 16; @shift=true; view.invalidate; false
        when 13; finish(view); true
        when 66,98; toggle_datum(view); true
        when 82,114; reverse_walls(view); true
        else; false
        end
      end
      def onKeyUp(key,repeat,flags,view)
        if key==16; @shift=false; view.invalidate; end
        if key==13 && !@picked.empty?; finish(view); return true; end
        false
      end
      def onReturn(view); finish(view); end
      def reverse_walls(view)
        @picked.each_value { |p| p[:normal]=G.mul(p[:normal],-1.0) if p[:kind]==:wall }
        view.invalidate
      end
      def getMenu(menu,*args)
        view=@model.active_view
        menu.add_item('선택 면 타일 생성 (Enter)') { finish(view) }
        menu.add_item('선택 벽 방향 반전 (R)') { reverse_walls(view) }
        menu.add_item('바닥 기준 지정 / 해제 (B)') { toggle_datum(view) }
        menu.add_item('선택 초기화') { @picked.clear; @datum=nil; @datum_pick=false; status; view.invalidate }
        menu.add_separator
        menu.add_item('타일 기본 설정') { @s=TileFinish.settings if TileFinish.options; status; view.invalidate }
      end
      def toggle_datum(view)
        if @datum || @datum_pick
          @datum=nil; @datum_pick=false
        else
          @datum_pick=true
        end
        @hover=nil; status; view.invalidate
      end
      def floor_base(p,floors)
        # Test the real floor footprint next to the clicked wall, not just its bounding box.
        candidates=floors.select do |f|
          G.adjacent_floor?(p,f,[0.0,1.0.mm,5.0.mm,15.0.mm],1.0.mm)
        end
        candidates.empty? ? nil : candidates.map { |f| f[:bounds][0][2] }.max
      end
      def detect_floor(p)
        # Shoot downward just inside the clicked side. Hidden geometry is ignored.
        # The first nearby horizontal surface supplies a datum, even above the original wall foot.
        lo,hi=p[:bounds]
        [2.0.mm,5.0.mm,15.0.mm].each do |d|
          pt=G.add(p[:hit],G.mul(p[:normal],d))
          pt[2]+=0.5.mm
          hit=@model.raytest([Geom::Point3d.new(pt),Geom::Vector3d.new(0,0,-1)],true)
          next unless hit && hit[1].last.is_a?(Sketchup::Face)
          z=hit[0].z.to_f
          next if z<lo[2]-1.0.mm || z>=hi[2]-0.1.mm || z>p[:hit][2]+0.5.mm
          face=hit[1].last
          tr=Geom::Transformation.new
          hit[1][0...-1].each { |e| tr=tr*e.transformation if e.respond_to?(:transformation) }
          mesh=face.mesh(0)
          pts=mesh.points.map { |v| v.transform(tr).to_a.map(&:to_f) }
          next if pts.empty? || pts.any? { |v| (v[2]-z).abs>0.1.mm }
          return z
        end
        nil
      rescue StandardError => e
        puts "타일 floor detect: #{e.message}"; nil
      end
      def wall_datum(p,floors)
        selected=floor_base(p,floors)
        # Explicit datum wins; selected raw floor adds its new finish only once.
        base=if @datum
          @datum
        elsif selected
          selected
        elsif @s[:base_mode]=='원본 면 전체'
          p[:bounds][0][2]
        else
          p[:auto_base]
        end
        return nil unless base
        if selected && (selected-base).abs<=0.1.mm && @s[:floor_join]=='사용'
          base+=@s[:floor].to_f.mm
        end
        base
      end
      # 바닥 면 둘레의 벽들: 바닥 테두리의 변마다 바로 바깥에 벽이 서 있으면, 그 변 길이만큼의 벽 면을 만든다.
      # (문 자리·턱처럼 벽이 없는 변은 뺀다. 벽 면 전체가 아니라 이 바닥에 닿는 만큼만이라 옆방으로 넘어가지 않는다)
      def walls_around(fp)
        return [] unless fp && fp[:kind]==:floor && fp[:loops].is_a?(Array) && fp[:loops][0]
        @around ||= {}
        key=[fp[:id],@s[:height],@s[:floor],@s[:floor_join]]
        return @around[key] if @around.key?(key)
        @around.clear
        lp=straighten(fp[:loops][0])
        lp=lp.reverse if loop_area(lp,[0.0,0.0,1.0])<0
        zf=lp[0][2]
        low=zf+(@s[:floor_join]=='사용' ? @s[:floor].to_f.mm : 0.0)
        out=[]
        lp.each_index do |i|
          a=lp[i]; b=lp[(i+1)%lp.size]
          d=G.sub(b,a); len=Math.hypot(d[0],d[1])
          next if len<30.0.mm
          u=[d[0]/len,d[1]/len,0.0]
          inw=[-u[1],u[0],0.0]            # 바닥 안쪽
          # 변을 따라가며 벽이 서 있는 구간만 고른다 (문 자리는 빼고 그 양옆 벽은 살린다)
          tops=[]
          has=lambda do |sd|
            org=Geom::Point3d.new(a[0]+u[0]*sd+inw[0]*10.0.mm,a[1]+u[1]*sd+inw[1]*10.0.mm,low+300.0.mm)
            hit=@model.raytest([org,Geom::Vector3d.new(-inw[0],-inw[1],0)],true)
            next false unless hit && hit[1].last.is_a?(Sketchup::Face) && org.distance(hit[0])<40.0.mm
            next false if hit[1].any? { |e| e.respond_to?(:get_attribute) && e.get_attribute(PREF,'generated',false) }
            tr=Geom::Transformation.new
            hit[1][0...-1].each { |e| tr=tr*e.transformation if e.respond_to?(:transformation) }
            f=hit[1].last
            next false if f.normal.transform(tr).z.abs>0.1
            tops << f.vertices.map { |v| v.position.transform(tr).z.to_f }.max
            true
          end
          edge_in=5.0.mm
          marks=[edge_in]
          sd=50.0.mm
          while sd<len-edge_in
            marks << sd; sd+=50.0.mm
          end
          marks << len-edge_in if len-edge_in>marks.last+1.0.mm
          flags=marks.map { |q| has.call(q) }
          runs=[]; start=nil
          marks.each_index do |k|
            if flags[k] && start.nil?
              start=k
            elsif !flags[k] && start
              runs << [start,k-1]; start=nil
            end
          end
          runs << [start,marks.size-1] if start
          bis=lambda do |yes,no|       # 벽이 있는 자리(yes)와 없는 자리(no) 사이의 경계
            9.times { mid=(yes+no)/2.0; has.call(mid) ? (yes=mid) : (no=mid) }
            yes
          end
          runs.each_with_index do |(k0,k1),ri|
            s0=k0.zero? ? 0.0 : bis.call(marks[k0],marks[k0-1])
            s1=k1==marks.size-1 ? len : bis.call(marks[k1],marks[k1+1])
            next if s1-s0<30.0.mm
            top=tops.min
            next if top.nil? || top<low+10.0.mm
            pa=k0.zero? ? [a[0],a[1],zf] : [a[0]+u[0]*s0,a[1]+u[1]*s0,zf]
            pb=k1==marks.size-1 ? [b[0],b[1],zf] : [a[0]+u[0]*s1,a[1]+u[1]*s1,zf]
            rect=[pa,pb,[pb[0],pb[1],top],[pa[0],pa[1],top]]
            mid=G.mul(G.add(pa,pb),0.5)
            out << {root:nil,id:[:around,fp[:id],i,ri],face:fp[:face],polys:[rect],loops:[rect],kind: :wall,normal:inw,bounds:G.bounds([rect]),hit:[mid[0],mid[1],low],fixed_low:low}
          end
        end
        @around[key]=out
      rescue StandardError => e
        puts "타일 둘레 벽: #{e.message}"; []
      end
      # 일직선 위에 놓인 꼭짓점을 뺀 테두리
      def straighten(lp)
        lp=G.clean(lp.dup)
        changed=true
        while changed && lp.size>3
          changed=false
          lp.each_index do |i|
            a=lp[i-1]; b=lp[i]; c=lp[(i+1)%lp.size]
            ab=G.sub(b,a); bc=G.sub(c,b); la=G.norm(G.sub(c,a))
            next unless la>1.0e-6 && G.norm(G.cross(ab,bc))/la<1.0e-5 && G.dot(ab,bc)>0
            lp.delete_at(i); changed=true; break
          end
        end
        lp
      end
      def loop_area(lp,n)
        u=[0.0,0.0,0.0]
        (1...lp.size-1).each { |i| u=G.add(u,G.cross(G.sub(lp[i],lp[0]),G.sub(lp[i+1],lp[0]))) }
        G.dot(u,n)/2.0
      end
      # 면의 테두리(바깥 + 구멍)를 높이로 자르고 세모로 나눈다. 틈 없이 나뉘었는지 확인되지 않으면 nil
      def outline_tris(loops,n,low,high)
        return nil unless loops.is_a?(Array) && !loops.empty?
        cut=loops.map { |lp| straighten(G.clip(G.clip(lp,low,true),high,false)) }
        outer=cut[0]; holes=cut[1..-1].select { |h| h.size>=3 }
        return nil if outer.size<3
        outer=outer.reverse if loop_area(outer,n)<0
        want=loop_area(outer,n)-holes.sum { |h| loop_area(h,n).abs }
        return nil unless want>1.0e-6
        all=[outer]+holes
        flat=Geom.tesselate(outer.map { |q| Geom::Point3d.new(q) },*holes.map { |h| h.map { |q| Geom::Point3d.new(q) } })
        verts=all.flatten(1)
        raw=[]
        flat.each_slice(3) do |t|
          next unless t.size==3
          raw << t.map { |q| a=q.to_a.map(&:to_f); verts.min_by { |v| G.norm(G.sub(v,a)) } }
        end
        tris=G.repair(raw).filter_map do |tri|
          tn=G.normal(tri); next unless tn
          G.dot(tn,n)<0 ? tri.reverse : tri
        end
        return nil if tris.empty?
        got=tris.sum { |t| loop_area(t,n) }
        return nil unless (got-want).abs<=[want*1.0e-6,1.0e-6].max
        return nil unless G.boundary(tris).size==all.sum(&:size)
        tris
      rescue StandardError => e
        puts "타일 테두리: #{e.message}"; nil
      end
      # 잘라 낸 세모 조각들을 한 번 바깥 테두리로 합쳤다가 다시 나눈다.
      # (면을 세모로 나눈 대각선이 위·아래 자르는 선과 만나는 자리에 군더더기 꼭짓점이 생기는데,
      #  그것이 코너 맞춤으로 밀리는 모서리 바로 옆에 있으면 타일이 접혀서 찌그러진다 → 일직선 위의 꼭짓점을 없앤다)
      def simplify(polys,n)
        return polys if polys.empty?
        segs=G.boundary(polys)
        return polys if segs.size<3
        nxt={}
        segs.each { |a,b| k=G.key(a); return polys if nxt.key?(k); nxt[k]=[a,b] }
        loops=[]
        until nxt.empty?
          k0=nxt.keys.first; k=k0; lp=[]
          loop do
            seg=nxt.delete(k); return polys unless seg
            lp << seg[0]; k=G.key(seg[1])
            break if k==k0
          end
          loops << lp
        end
        loops=loops.map do |lp|
          changed=true
          while changed && lp.size>3
            changed=false
            lp.each_index do |i|
              a=lp[i-1]; b=lp[i]; c=lp[(i+1)%lp.size]
              ab=G.sub(b,a); bc=G.sub(c,b); ac=G.sub(c,a)
              la=G.norm(ac)
              next unless la>1.0e-6 && G.norm(G.cross(ab,bc))/la<1.0e-5 && G.dot(ab,bc)>0
              lp.delete_at(i); changed=true; break
            end
          end
          lp
        end
        return polys if loops.any? { |lp| lp.size<3 }
        signed=lambda { |lp| u=[0.0,0.0,0.0]; (1...lp.size-1).each { |i| u=G.add(u,G.cross(G.sub(lp[i],lp[0]),G.sub(lp[i+1],lp[0]))) }; G.dot(u,n) }
        outer=loops.select { |lp| signed.call(lp)>0 }; holes=loops-outer
        return polys if outer.empty? || (outer.size>1 && !holes.empty?)
        tris=[]
        outer.each do |lp|
          flat=Geom.tesselate(lp.map { |q| Geom::Point3d.new(q) },*(outer.size==1 ? holes.map { |h| h.map { |q| Geom::Point3d.new(q) } } : []))
          flat.each_slice(3) do |t|
            next unless t.size==3
            tri=t.map { |q| q.to_a.map(&:to_f) }
            # 원래 꼭짓점 좌표로 맞춘다 (끝자리 오차로 이웃 조각과 어긋나지 않게)
            tri=tri.map { |q| (outer+holes).flatten(1).min_by { |v| G.norm(G.sub(v,q)) } }
            tn=G.normal(tri); next unless tn
            tris << (G.dot(tn,n)<0 ? tri.reverse : tri)
          end
        end
        return polys if tris.empty?
        # 넓이가 같아야 한다 (다르면 예전 방식 그대로)
        area=lambda { |ps| ps.sum { |q| u=[0.0,0.0,0.0]; (1...q.size-1).each { |i| u=G.add(u,G.cross(G.sub(q[i],q[0]),G.sub(q[i+1],q[0]))) }; G.norm(u)/2.0 } }
        a0=area.call(polys); a1=area.call(tris)
        return polys unless (a0-a1).abs<=[a0*1.0e-6,1.0e-6].max
        # 다시 나눈 조각들의 바깥 테두리가 정리한 테두리와 변 수가 같아야 한다 (틈이 있으면 예전 방식 그대로)
        G.boundary(tris).size==loops.sum(&:size) ? tris : polys
      rescue StandardError => e
        puts "타일 테두리 정리: #{e.message}"; polys
      end
      def prepare(items)
        floors=items.select { |p| p[:kind]==:floor }
        items.filter_map do |p|
          low=high=nil
          if p[:kind]==:wall
            low=p[:fixed_low] || wall_datum(p,floors)
            next unless low
            high=low+@s[:height].to_f.mm if @s[:height].to_f>0
          end
          # 먼저 면의 테두리로 직접 만든다 (스케치업이 면을 나눈 세모에는 일직선으로 납작한 것이 섞여 있어
          # 그대로 쓰면 닫힌 덩어리가 안 되는 면이 있다). 안 되면 예전처럼 세모 조각으로 만든다
          polys=outline_tris(p[:loops],p[:normal],low,high)
          unless polys
            polys=G.polygons(G.repair(p[:polys]),p[:normal],low,high)
            polys=simplify(polys,p[:normal]) if p[:kind]==:wall
          end
          next if polys.empty?
          p.merge(clipped:polys,edges:G.vertical_edges(polys),thickness:(p[:kind]==:floor ? @s[:floor] : @s[:wall]).to_f.mm)
        end
      end
      def draw(view)
        Bar.draw(view,'벽 마감 높이',height_label)
        list=prepare(@picked.values)
        if @hover && !@datum_pick && !@picked.key?(@hover[:id])
          hp=prepare(@picked.values+[@hover]).find { |p| p[:id]==@hover[:id] }
          draw_face(view,hp,[],Sketchup::Color.new(45,200,130,65),Sketchup::Color.new(20,175,100)) if hp
          # Shift 를 누르고 있으면 둘레 벽도 미리 보여 준다
          if @shift && @hover[:kind]==:floor
            ws=prepare(walls_around(@hover))
            ws.each { |w| draw_face(view,w,@s[:miter]=='사용' ? ws.reject { |q| q[:id]==w[:id] } : [],Sketchup::Color.new(245,157,50,70),Sketchup::Color.new(245,140,25)) }
          end
        end
        list.each do |p|
          neigh=neighbors(p,list)
          color=p[:kind]==:floor ? Sketchup::Color.new(40,145,245,85) : Sketchup::Color.new(245,157,50,85)
          line=p[:kind]==:floor ? Sketchup::Color.new(35,125,245) : Sketchup::Color.new(245,140,25)
          draw_face(view,p,neigh,color,line)
        end
      rescue StandardError => e
        puts "타일 preview: #{e.message}"
      end
      def neighbors(p,list)
        return [] unless p[:kind]==:wall && @s[:miter]=='사용'
        list.select { |q| q[:kind]==:wall && q[:id]!=p[:id] }
      end
      def draw_face(view,p,neigh,color,line)
        own=p[:edges]; n=p[:normal]; t=p[:thickness]
        off=lambda { |a| Geom::Point3d.new(G.add(a,G.miter_vector(a,n,own,neigh,t+0.15.mm))) }
        tris=p[:clipped].flat_map { |poly| G.triangles(poly).flat_map { |tri| tri.map { |a| off.call(a) } } }
        view.drawing_color=color; view.draw(GL_TRIANGLES,tris) unless tris.empty?
        edges=G.boundary(p[:clipped]).flatten(1).map { |a| off.call(a) }
        view.line_width=2; view.drawing_color=line; view.draw(GL_LINES,edges) unless edges.empty?
      end
      def getExtents
        bb=Geom::BoundingBox.new; bb.add(@model.bounds)
        (@picked.values+[@hover].compact).each do |p|
          p[:bounds].each { |a| bb.add(Geom::Point3d.new(a)); bb.add(Geom::Point3d.new(G.add(a,[500.mm,500.mm,500.mm]))); bb.add(Geom::Point3d.new(G.sub(a,[500.mm,500.mm,500.mm]))) }
        end
        bb
      end
      def add_solid(parent,p,neigh,index,ptr=nil)
        group=parent.entities.add_group
        group.name="#{p[:kind]==:floor ? '바닥' : '벽'} #{index} | #{(p[:thickness].to_f*25.4).round(2)}mm"
        group.set_attribute(PREF,'generated',true)
        # All mesh vertices are translated around a local origin to improve precision.
        origin=p[:clipped][0][0]
        group.transformation=Geom::Transformation.translation(Geom::Vector3d.new(origin))
        # 들어갈 그룹이 옮겨져 있어도 제자리에 생기게 한다
        group.transformation=ptr.inverse*group.transformation if ptr && !ptr.identity?
        polys=G.shell(p[:clipped],p[:normal],p[:thickness],neigh)
        mesh=Geom::PolygonMesh.new
        polys.each do |poly|
          G.triangles(poly).each do |tri|
            mesh.add_polygon(*tri.map { |a| Geom::Point3d.new(G.sub(a,origin)) })
          end
        end
        group.entities.fill_from_mesh(mesh,true,0)
        edges=group.entities.grep(Sketchup::Edge)
        raise "#{group.name}: 닫힌 입체를 만들 수 없는 면입니다. 작은 모서리 또는 겹친 면을 확인해 주세요." if edges.empty? || edges.any? { |e| e.faces.length!=2 }
        # 평평한 면을 삼각형으로 나누던 속선은 숨기지 않고 지운다 (면을 고르면 대각선 점선이 보이던 것). 실제 모서리 선은 그대로 둔다
        flat=edges.select { |e| a,b=e.faces; a.normal.dot(b.normal)>0.999999 }
        flat.each { |e| e.erase! if e.valid? && e.faces.length==2 && e.faces[0].normal.dot(e.faces[1].normal)>0.999999 }
        # 지우다가 한 면 안에 홀로 남은 선이 있으면 그것도 지운다
        group.entities.grep(Sketchup::Edge).each { |e| e.erase! if e.valid? && e.faces.length<2 }
        raise "#{group.name}: 닫힌 입체를 만들 수 없는 면입니다. 작은 모서리 또는 겹친 면을 확인해 주세요." if group.entities.grep(Sketchup::Face).empty?
        group
      end
      # 같은 공간에 이미 만든 타일 묶음이 있으면 거기에 이어 넣는다 (한 공간 = 한 묶음). 없으면 새로 만든다.
      # 같은 공간인지는 '서로 보이는가'로 가린다: 새로 누른 면 앞에서 그 묶음의 타일까지 벽에 막히지 않고 닿으면 같은 공간이다.
      # (전에는 가까이 있기만 하면 이어 넣어서, 벽 하나 사이의 옆 공간 타일까지 한 묶음이 됐다 → 칠하면 옆 공간까지 칠해졌다)
      def master_for(list,skip=[])
        ms=TileFinish.finish_groups(@model).select { |q| TileFinish.finish_master?(q) && !q.locked? && !skip.include?(q) }
        far=6000.0.mm
        cand=ms.select do |q|
          b=q.bounds
          list.any? { |p| h=p[:hit]; h[0]>b.min.x-far && h[0]<b.max.x+far && h[1]>b.min.y-far && h[1]<b.max.y+far && h[2]>b.min.z-far && h[2]<b.max.z+far }
        end
        near=cand.select { |q| same_room?(q,list) }
        g=near.min_by { |q| q.bounds.diagonal }
        if g
          g.make_unique
          return(@last_master=TileFinish.mark_master(g))
        end
        @last_master=TileFinish.mark_master(@model.entities.add_group)
      end
      # 여러 바닥을 한꺼번에 골라 만들 때: 바닥(구역)마다 따로 나눈다 → 구역마다 다른 묶음이 된다.
      # 벽은 그 벽이 둘러싼 바닥의 구역으로 간다. 서로 붙어 있는 바닥(한 공간을 나눠 그린 면)은 한 구역이다.
      def zones(list)
        floors=list.select { |p| p[:kind]==:floor && p[:loops].is_a?(Array) && p[:loops][0] && p[:loops][0].size>=3 }
        return [list] if floors.size<2
        # 점 q 에서 테두리 lp 까지의 거리 (평면에서, 안쪽이면 0)
        dist=lambda do |q,lp|
          inside=false; best=nil
          lp.each_index do |i|
            a=lp[i]; c=lp[(i+1)%lp.size]
            inside=!inside if ((a[1]>q[1])!=(c[1]>q[1])) && q[0]<(c[0]-a[0])*(q[1]-a[1])/(c[1]-a[1])+a[0]
            dx=c[0]-a[0]; dy=c[1]-a[1]; l2=dx*dx+dy*dy
            k=l2<1.0e-12 ? 0.0 : [[((q[0]-a[0])*dx+(q[1]-a[1])*dy)/l2,0.0].max,1.0].min
            d=Math.hypot(q[0]-a[0]-dx*k,q[1]-a[1]-dy*k)
            best=d if best.nil? || d<best
          end
          inside ? 0.0 : best
        end
        # 붙어 있는 바닥끼리 한 구역으로
        gid=(0...floors.size).to_a
        floors.each_index do |i|
          (i+1...floors.size).each do |j|
            a=floors[i][:loops][0]; c=floors[j][:loops][0]
            next unless (a[0][2]-c[0][2]).abs<1.0.mm
            touch=a.any? { |v| dist.call(v,c)<2.0.mm } || c.any? { |v| dist.call(v,a)<2.0.mm }
            next unless touch
            from=gid[j]; to=gid[i]
            gid.map! { |g| g==from ? to : g }
          end
        end
        return [list] if gid.uniq.size<2
        groups=Hash.new { |h,k| h[k]=[] }
        floors.each_with_index { |f,i| groups[gid[i]] << f }
        rest=[]
        (list-floors).each do |p|
          bb=p[:bounds]; n=p[:normal] || [0.0,0.0,0.0]
          c=[(bb[0][0]+bb[1][0])/2.0,(bb[0][1]+bb[1][1])/2.0]
          best=nil
          floors.each_with_index do |f,i|
            d=[dist.call([c[0]+n[0]*40.0.mm,c[1]+n[1]*40.0.mm],f[:loops][0]),dist.call(c,f[:loops][0])].min
            best=[d,gid[i]] if best.nil? || d<best[0]
          end
          best && best[0]<300.0.mm ? groups[best[1]] << p : rest << p
        end
        out=groups.values
        out << rest unless rest.empty?
        out
      end
      # 묶음 q 의 타일이 새로 누른 면들 앞에서 (벽에 막히지 않고) 보이는가
      # 묶음 안 '바닥 타일'의 윗면 테두리들 (모델 좌표, 인치) — 그 묶음이 차지한 공간의 바닥 모양
      def floor_loops(q)
        out=[]
        walk=lambda do |ents,tr,depth|
          ents.each do |x|
            if x.is_a?(Sketchup::Face)
              n=x.normal.transform(tr)
              next unless n.z>0.99*n.length
              out << x.outer_loop.vertices.map { |v| w=v.position.transform(tr); [w.x.to_f,w.y.to_f,w.z.to_f] }
            elsif x.is_a?(Sketchup::Group) && depth<3
              walk.call(x.entities,tr*x.transformation,depth+1)
            end
          end
        end
        q.entities.grep(Sketchup::Group).each { |b| walk.call(b.entities,q.transformation*b.transformation,0) if b.valid? && b.name=='바닥 타일' }
        out
      end
      # 점 pt 에서 테두리 lp 까지의 거리 (평면에서, 안쪽이면 0)
      def loop_dist(pt,lp)
        inside=false; best=nil
        lp.each_index do |i|
          a=lp[i]; c=lp[(i+1)%lp.size]
          inside=!inside if ((a[1]>pt[1])!=(c[1]>pt[1])) && pt[0]<(c[0]-a[0])*(pt[1]-a[1])/(c[1]-a[1])+a[0]
          dx=c[0]-a[0]; dy=c[1]-a[1]; l2=dx*dx+dy*dy
          k=l2<1.0e-12 ? 0.0 : [[((pt[0]-a[0])*dx+(pt[1]-a[1])*dy)/l2,0.0].max,1.0].min
          d=Math.hypot(pt[0]-a[0]-dx*k,pt[1]-a[1]-dy*k)
          best=d if best.nil? || d<best
        end
        inside ? 0.0 : best
      end
      # 테두리 lp 의 둘레 가운데 테두리 c 에 닿아 있는(또는 안에 든) 길이
      def loop_contact(lp,c)
        len=0.0
        lp.each_index do |i|
          a=lp[i]; b=lp[(i+1)%lp.size]
          l=Math.hypot(b[0]-a[0],b[1]-a[1])
          next if l<1.0.mm
          n=[(l/50.0.mm).ceil,1].max
          hit=(0...n).count { |k| t=(k+0.5)/n; loop_dist([a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t],c)<2.0.mm }
          len+=l*hit/n
        end
        len
      end
      # 같은 공간인가.
      #   묶음에 바닥 타일이 있으면 그 바닥 모양으로 가린다 — 새 바닥이 그 바닥과 겹치거나 길게(1100 넘게) 붙어 있을 때, 새 벽이 그 바닥을 보고 서 있을 때만 같은 공간이다.
      #   (전에는 '서로 보이는가'로 가렸는데, 문을 달기 전에는 문 자리로 옆 공간 타일이 보여서 옆 공간까지 한 묶음이 됐다. 문 자리에서 바닥끼리 닿는 길이는 문 폭이라 1100 을 넘지 않는다)
      #   바닥 타일이 없는 묶음(벽만 붙인 곳)은 전처럼 서로 보이는지로 가린다
      def same_room?(q,list)
        fl=floor_loops(q)
        return seen_room?(q,list) if fl.empty?
        nf=list.select { |p| p[:kind]==:floor && p[:loops].is_a?(Array) && p[:loops][0] && p[:loops][0].size>=3 }
        unless nf.empty?
          return nf.any? do |p|
            lp=p[:loops][0]
            fl.any? { |c| (lp[0][2]-c[0][2]).abs<150.0.mm && (loop_contact(lp,c)>1100.0.mm || loop_contact(c,lp)>1100.0.mm || loop_dist([p[:hit][0],p[:hit][1]],c)<1.0.mm) }
          end
        end
        list.any? do |p|
          bb=p[:bounds]; n=p[:normal] || [0.0,0.0,0.0]
          c0=[(bb[0][0]+bb[1][0])/2.0,(bb[0][1]+bb[1][1])/2.0]
          fl.any? { |c| loop_dist([c0[0]+n[0]*40.0.mm,c0[1]+n[1]*40.0.mm],c)<60.0.mm }          # 벽 앞(공간 쪽) 40 지점이 그 바닥 위에 있는가 (벽 뒤편 옆 공간의 바닥은 벽 두께만큼 떨어져 있어 걸리지 않는다)
        end
      rescue StandardError => e
        puts "같은 공간 확인 오류: #{e.message}"
        false
      end
      def seen_room?(q,list)
        tr0=q.transformation
        targets=[]
        (q.entities.grep(Sketchup::Group)+[q]).each do |b|
          tr=b.equal?(q) ? tr0 : tr0*b.transformation
          b.entities.grep(Sketchup::Face).sort_by { |f| -f.area }.first(12).each { |f| targets << f.bounds.center.transform(tr) }
        end
        return false if targets.empty?
        list.each do |p|
          h=p[:hit]; n=p[:normal]
          hp=Geom::Point3d.new(h[0],h[1],h[2])
          nv=n ? Geom::Vector3d.new(n[0],n[1],n[2]) : Geom::Vector3d.new(0,0,1)
          next unless nv.valid?
          nv.normalize!
          (p[:kind]==:floor ? [300.0.mm,1000.0.mm] : [40.0.mm,300.0.mm]).each do |off|     # 누른 면의 앞쪽(공간 쪽)에서만 본다
            s=hp.offset(nv,off)
            targets.each do |t|
              d=s.distance(t)
              hit=@model.raytest([s,t-s],true)
              return true if hit.nil? || s.distance(hit[0])>=d-80.0.mm || hit[1].include?(q)
            end
          end
        end
        false
      rescue StandardError => e
        puts "같은 공간 확인 오류: #{e.message}"
        false
      end
      # '벽 타일' 그룹에 넣은 벽 면들 (모델 좌표, 인치)
      def wall_parts(bucket)
        raw=bucket.get_attribute(PREF,'walls',nil)
        return [] unless raw.is_a?(String) && !raw.empty?
        require 'json'
        JSON.parse(raw).map { |h| {clipped:h['c'],normal:h['n'],thickness:h['t'].to_f} }.select { |h| h[:clipped].is_a?(Array) && !h[:clipped].empty? && h[:normal].is_a?(Array) }
      rescue StandardError
        []
      end
      def save_wall_parts(bucket,all)
        require 'json'
        bucket.set_attribute(PREF,'walls',JSON.generate(all.map { |q| {'c'=>q[:clipped].map { |poly| poly.map { |v| v.map(&:to_f) } },'n'=>q[:normal].map(&:to_f),'t'=>q[:thickness].to_f} }))
      rescue StandardError
        nil
      end
      # 같은 벽 면을 다시 누른 것인가 (방향이 같고 범위가 겹친다 → 새것으로 바꾼다)
      def same_wall?(a,b)
        return false unless G.dot(a[:normal],b[:normal])>0.999
        la,ha=G.bounds(a[:clipped]); lb,hb=G.bounds(b[:clipped])
        d=G.dot(G.sub(la,lb),b[:normal]).abs
        return false if d>0.5.mm
        (0..2).all? { |i| b[:normal][i].abs>0.9 || [ha[i],hb[i]].min-[la[i],lb[i]].max>1.0.mm }
      end
      # 한 그룹 안에 넣은 벽 타일들을 한 덩어리로 다듬는다: 코너에서 맞닿아 속에 묻힌 면과, 같은 평면에 남은 선을 지운다
      def weld_walls(bucket)
        ents=bucket.entities
        3.times do
          inner=ents.grep(Sketchup::Face).select { |f| f.valid? && f.edges.all? { |e| e.faces.length>=3 } }
          break if inner.empty?
          ents.erase_entities(inner)
        end
        flat=ents.grep(Sketchup::Edge).select { |e| e.valid? && e.faces.length==2 && e.faces[0].normal.dot(e.faces[1].normal)>0.999999 }
        ents.erase_entities(flat) unless flat.empty?
        lone=ents.grep(Sketchup::Edge).select { |e| e.valid? && e.faces.empty? }
        ents.erase_entities(lone) unless lone.empty?
      rescue StandardError => e
        puts "타일 벽 합치기: #{e.message}"
      end
      def finish(view)
        return if @busy || @picked.empty?
        @busy=true; started=false
        begin
          raise '그룹 편집을 종료한 뒤 다시 실행해 주세요.' if @model.active_path
          raise '원본 면이 변경되었습니다. 다시 선택해 주세요.' unless @picked.values.all? { |p| p[:face].valid? }
          floors=@picked.values.select { |p| p[:kind]==:floor }
          if @picked.values.any? { |p| p[:kind]==:wall && p[:fixed_low].nil? && wall_datum(p,floors).nil? }
            raise '바닥 높이를 감지하지 못했습니다. B 키로 기준 바닥을 지정한 뒤 Enter를 누르세요.'
          end
          list=prepare(@picked.values)
          raise '지정한 높이에서 생성 가능한 면이 없습니다.' if list.empty?
          @model.start_operation('타일 마감 생성',true); started=true
          masters=[]
          zones(list).each do |sub|
            master=master_for(sub,masters)      # 구역마다 따로: 이번에 다른 구역이 쓴 묶음에는 넣지 않는다
            masters << master
            [:floor,:wall].each do |kind|
              parts=sub.select { |p| p[:kind]==kind }; next if parts.empty?
              title=kind==:floor ? '바닥 타일' : '벽 타일'
              bucket=master.entities.grep(Sketchup::Group).find { |q| q.valid? && q.name==title && q.get_attribute(PREF,'generated',false) }
              if bucket
                bucket.make_unique
              else
                bucket=master.entities.add_group; bucket.name=title; bucket.set_attribute(PREF,'generated',true)
              end
              ptr=master.transformation*bucket.transformation
              if kind==:wall
                # 벽 타일은 면마다 따로 그룹을 두지 않고 '벽 타일' 한 그룹 안에 한 덩어리로 넣는다.
                # 전에 이 그룹에 넣은 벽 면들도 기억해 두었다가 함께 다시 만든다 → 하나씩 따로 눌러도 코너가 서로 맞춰진다
                all=wall_parts(bucket)
                parts.each do |p|
                  q={clipped:p[:clipped],normal:p[:normal],thickness:p[:thickness].to_f}
                  all.reject! { |o| same_wall?(o,q) }
                  all << q
                end
                all.each_with_index { |q,i| q[:kind]=:wall; q[:id]=i; q[:edges]=G.vertical_edges(q[:clipped]) }
                loose=bucket.entities.grep(Sketchup::Face)+bucket.entities.grep(Sketchup::Edge)
                bucket.entities.erase_entities(loose) unless loose.empty?
                all.each_with_index do |q,i|
                  neigh=@s[:miter]=='사용' ? all.reject { |o| o.equal?(q) } : []
                  add_solid(bucket,q,neigh,i+1,ptr).explode
                end
                weld_walls(bucket)
                save_wall_parts(bucket,all)
              else
                # 바닥 타일도 면마다 따로 그룹을 두지 않고 '바닥 타일' 한 그룹 안에 한 덩어리로 넣는다 (디딤판도 여기에 들어간다)
                bucket.entities.grep(Sketchup::Group).select { |q| q.get_attribute(PREF,'generated',false) }.each(&:explode)
                parts.each_with_index { |p,i| add_solid(bucket,p,neighbors(p,sub),i+1,ptr).explode }
                Entry.weld(bucket.entities)
              end
            end
          end
          @model.commit_operation; started=false
          skipped=@picked.length-list.length
          @picked.clear; @hover=nil; @datum=nil; @datum_pick=false
          @model.selection.clear; masters.each { |q| @model.selection.add(q) if q.valid? }
          UI.messagebox("높이 범위 밖의 #{skipped}개 면은 제외했습니다.") if skipped>0
        rescue StandardError => e
          @model.abort_operation if started
          puts "타일 마감: #{e.message}\n#{e.backtrace.join("\n") }"
          UI.messagebox("타일 생성 실패: #{e.message}")
        ensure
          @busy=false; status; view.invalidate
        end
      end
    end
    require File.join(__dir__, 'jendai')
    require File.join(__dir__, 'partition')
    require File.join(__dir__, 'join')
    load File.join(__dir__, 'jendai_panel.rb')
    require File.join(__dir__, 'bath')
    load File.join(__dir__, 'bath_auto.rb')
    load File.join(__dir__, 'entry.rb')
    load File.join(__dir__, 'drain.rb')
    load File.join(__dir__, 'bar_keep.rb')
    unless file_loaded?(__FILE__)
      cmd=UI::Command.new('타일 마감 생성') { TileFinish.start }
      cmd.tooltip='타일 마감 생성'; cmd.status_bar_text='면 클릭 / Shift 다중 선택 / Enter 생성'
      cmd.small_icon=File.join(__dir__,'tile24.png'); cmd.large_icon=File.join(__dir__,'tile48.png')
      opt=UI::Command.new('타일 마감 설정') { TileFinish.options }
      opt.tooltip='타일 두께 및 벽 높이 설정'; opt.small_icon=File.join(__dir__,'settings24.png'); opt.large_icon=File.join(__dir__,'settings48.png')
      jen=UI::Command.new('인조대리석 젠다이') { Jendai.start(:stone) }
      jo=UI::Command.new('졸리컷 젠다이') { Jendai.start(:jolly) }
      pt=UI::Command.new('조적파티션') { Partition.start }
      js=UI::Command.new('젠다이·조적파티션 설정') { Jendai.options }
      jd=UI::Command.new('젠다이·조적파티션') { Jendai.open_panel }
      jd.tooltip='젠다이 · 조적파티션'; jd.status_bar_text='화면 아래 막대에서 인조대리석 젠다이 / 졸리컷 젠다이 / 조적파티션 / 하프파티션을 고르고, 벽에 마우스를 올려 클릭합니다'
      jd.small_icon=File.join(__dir__,'jendai24.png'); jd.large_icon=File.join(__dir__,'jendai48.png')
      ba=UI::Command.new('아크릴욕조') { Bath.start }
      ba.tooltip='아크릴욕조 넣기'; ba.status_bar_text='욕조 자리에 그린 바닥 사각형을 클릭하면 그 크기에 맞춘 욕조가 생깁니다 | Tab: 머리 쪽 바꾸기 / 숫자+엔터: 윗면 높이'
      ba.small_icon=File.join(__dir__,'bath24.png'); ba.large_icon=File.join(__dir__,'bath48.png')
      bt=UI::Command.new('욕조 옆 타일') { Bath.apron_start }
      bt.tooltip='욕조 옆 타일'; bt.status_bar_text='욕조 옆면에 마우스를 올리고 클릭하면 타일 마감 그룹 안에 그 면의 타일이 생깁니다 (바닥에서 림 밑면까지) | 숫자+엔터: 림 끝에서 들어가는 깊이'
      bt.small_icon=File.join(__dir__,'bathtile24.png'); bt.large_icon=File.join(__dir__,'bathtile48.png')
      [[jen,'jendai','인조대리석 20T 젠다이 생성 | Tab: 좌우 전환'],[jo,'jolly','졸리컷 2mm 젠다이 생성 | Tab: 좌우 전환'],[pt,'partition','조적파티션 생성 | Tab: 좌우 / H: 높이 / M: 위치 / J: 졸리컷'],[js,'jsettings','젠다이 및 조적파티션 설정']].each do |c,icon,tip|
        c.tooltip=tip; c.status_bar_text=tip; c.small_icon=File.join(__dir__,icon+'24.png'); c.large_icon=File.join(__dir__,icon+'48.png')
      end
      vis=UI::Command.new('타일 마감 켜기/끄기') { TileFinish.toggle_visible }
      vis.tooltip='타일·젠다이 마감 켜기/끄기'; vis.status_bar_text='만든 타일·젠다이 마감을 한 번에 숨기거나 다시 보이게 합니다. 켜져 있으면 버튼이 눌린 모양입니다.'
      vis.small_icon=File.join(__dir__,'eye24.png'); vis.large_icon=File.join(__dir__,'eye48.png')
      # 켜져 있으면 뜬 눈, 꺼져 있으면 감은 눈으로 아이콘을 바꾼다
      eye_state=nil
      vis.set_validation_proc do
        on=TileFinish.finish_visible?
        if on!=eye_state
          eye_state=on
          n=on ? 'eye' : 'eye_off'
          vis.small_icon=File.join(__dir__,n+'24.png'); vis.large_icon=File.join(__dir__,n+'48.png')
        end
        on ? MF_CHECKED : MF_UNCHECKED
      end
      @toolbar=UI::Toolbar.new('타일 마감'); @toolbar.add_item(cmd); @toolbar.add_item(opt); @toolbar.add_separator; @toolbar.add_item(jd); @toolbar.add_item(ba); en=Entry.commands; en.first(2).each { |c| @toolbar.add_item(c) }; @toolbar.add_separator; @toolbar.add_item(vis); @toolbar.restore
      @toolbar.show if @toolbar.get_last_state==TB_NEVER_SHOWN
      menu=UI.menu('Extensions').add_submenu('타일 마감'); menu.add_item(cmd); menu.add_item(opt); menu.add_item(vis); menu.add_separator; menu.add_item(jd); menu.add_item(js); menu.add_item(ba); menu.add_item(bt); en.each { |x| menu.add_item(x) }; menu.add_item('기존 젠다이·파티션 접합부 통합') { Join.repair }; menu.add_item('기존 젠다이 마감 전환') { Jendai.start(:convert) }; menu.add_separator; menu.add_item('선택한 타일·젠다이 그룹 통합') { TileFinish.merge_finish_groups }
      @entry_ui=true; @sill_ui=true; @jen_ui=true
      file_loaded(__FILE__)
    end
    # 스케치업을 다시 켜기 전까지 쓰는 임시 메뉴 (도구모음 버튼은 다시 켜면 생긴다)
    unless @entry_ui
      @entry_ui=true; @sill_ui=true
      Entry.commands.each { |c| UI.menu('Extensions').add_item(c) }
    end
    # 욕실 문턱: 스케치업을 다시 켜기 전까지 쓰는 임시 메뉴 (도구모음 버튼은 다시 켜면 생긴다)
    unless @sill_ui
      @sill_ui=true
      UI.menu('Extensions').add_item(Entry.commands[2])
    end
    @jen_ui=true
  end
end

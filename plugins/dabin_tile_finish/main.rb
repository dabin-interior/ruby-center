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
    class FinishTool
      def initialize
        @picked={}; @hover=nil; @shift=false; @busy=false; @datum=nil; @datum_pick=false
      end
      def activate
        @model=Sketchup.active_model; @s=TileFinish.settings; status
      end
      def deactivate(view); view.invalidate; end
      def resume(view); status; view.invalidate; end
      def status
        Sketchup.set_status_text("타일 | 클릭: #{@s[:click]} / Shift: 추가·제외 / Enter 또는 우클릭: 생성 / B: 바닥 기준 지정 / R: 방향 반전 / Esc: 취소 | 선택 #{@picked.size}면#{@datum ? " | 기준 Z #{(@datum*25.4).round(1)}mm" : ""}#{@datum_pick ? " | 기준 바닥을 클릭하세요" : ""}",SB_PROMPT)
      end
      def onCancel(reason,view)
        @picked.clear; @hover=nil; @shift=false; @datum=nil; @datum_pick=false; status; view.invalidate
      end
      def onMouseMove(flags,x,y,view)
        @hover=pick(x,y,view)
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
        p[:auto_base]=detect_floor(p) if kind==:wall && @s[:base_mode]=='자동 감지' && !@datum_pick
        p
      rescue StandardError => e
        puts "타일 pick: #{e.message}"; nil
      end
      def onLButtonDown(flags,x,y,view)
        return if @busy
        p=pick(x,y,view); return unless p
        if @datum_pick
          if p[:kind]!=:floor
            UI.beep; return
          end
          @datum=p[:bounds][0][2]; @datum_pick=false; @hover=nil
          status; view.invalidate; return
        end
        shift=@shift || (flags & CONSTRAIN_MODIFIER_MASK)!=0
        if shift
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
        when 16; @shift=true; false
        when 13; finish(view); true
        when 66,98; toggle_datum(view); true
        when 82,114; reverse_walls(view); true
        else; false
        end
      end
      def onKeyUp(key,repeat,flags,view)
        if key==16; @shift=false; end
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
      def prepare(items)
        floors=items.select { |p| p[:kind]==:floor }
        items.filter_map do |p|
          low=high=nil
          if p[:kind]==:wall
            low=wall_datum(p,floors)
            next unless low
            high=low+@s[:height].to_f.mm if @s[:height].to_f>0
          end
          polys=G.polygons(p[:polys],p[:normal],low,high)
          next if polys.empty?
          p.merge(clipped:polys,edges:G.vertical_edges(polys),thickness:(p[:kind]==:floor ? @s[:floor] : @s[:wall]).to_f.mm)
        end
      end
      def draw(view)
        list=prepare(@picked.values)
        if @hover && !@datum_pick && !@picked.key?(@hover[:id])
          hp=prepare(@picked.values+[@hover]).find { |p| p[:id]==@hover[:id] }
          draw_face(view,hp,[],Sketchup::Color.new(45,200,130,65),Sketchup::Color.new(20,175,100)) if hp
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
      def add_solid(parent,p,neigh,index)
        group=parent.entities.add_group
        group.name="#{p[:kind]==:floor ? '바닥' : '벽'} #{index} | #{(p[:thickness].to_f*25.4).round(2)}mm"
        group.set_attribute(PREF,'generated',true)
        # All mesh vertices are translated around a local origin to improve precision.
        origin=p[:clipped][0][0]
        group.transformation=Geom::Transformation.translation(Geom::Vector3d.new(origin))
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
      def finish(view)
        return if @busy || @picked.empty?
        @busy=true; started=false
        begin
          raise '그룹 편집을 종료한 뒤 다시 실행해 주세요.' if @model.active_path
          raise '원본 면이 변경되었습니다. 다시 선택해 주세요.' unless @picked.values.all? { |p| p[:face].valid? }
          floors=@picked.values.select { |p| p[:kind]==:floor }
          if @picked.values.any? { |p| p[:kind]==:wall && wall_datum(p,floors).nil? }
            raise '바닥 높이를 감지하지 못했습니다. B 키로 기준 바닥을 지정한 뒤 Enter를 누르세요.'
          end
          list=prepare(@picked.values)
          raise '지정한 높이에서 생성 가능한 면이 없습니다.' if list.empty?
          @model.start_operation('타일 마감 생성',true); started=true
          master=TileFinish.mark_master(@model.entities.add_group)
          [:floor,:wall].each do |kind|
            parts=list.select { |p| p[:kind]==kind }; next if parts.empty?
            bucket=master.entities.add_group; bucket.name=kind==:floor ? '바닥 타일' : '벽 타일'; bucket.set_attribute(PREF,'generated',true)
            parts.each_with_index { |p,i| add_solid(bucket,p,neighbors(p,list),i+1) }
          end
          @model.commit_operation; started=false
          skipped=@picked.length-list.length
          @picked.clear; @hover=nil; @datum=nil; @datum_pick=false
          @model.selection.clear; @model.selection.add(master)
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
    require File.join(__dir__, 'bath')
    load File.join(__dir__, 'entry.rb')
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
      @toolbar=UI::Toolbar.new('타일 마감'); @toolbar.add_item(cmd); @toolbar.add_item(opt); @toolbar.add_separator; [jen,jo,pt,js].each { |c| @toolbar.add_item(c) }; @toolbar.add_item(ba); @toolbar.add_item(bt); en=Entry.commands; en.each { |c| @toolbar.add_item(c) }; @toolbar.add_separator; @toolbar.add_item(vis); @toolbar.restore
      @toolbar.show if @toolbar.get_last_state==TB_NEVER_SHOWN
      menu=UI.menu('Extensions').add_submenu('타일 마감'); menu.add_item(cmd); menu.add_item(opt); menu.add_item(vis); menu.add_separator; [jen,jo,pt,js].each { |c| menu.add_item(c) }; menu.add_item(ba); menu.add_item(bt); en.each { |x| menu.add_item(x) }; menu.add_item('기존 젠다이·파티션 접합부 통합') { Join.repair }; menu.add_item('기존 젠다이 마감 전환') { Jendai.start(:convert) }; menu.add_separator; menu.add_item('선택한 타일·젠다이 그룹 통합') { TileFinish.merge_finish_groups }
      @entry_ui=true
      file_loaded(__FILE__)
    end
    # 스케치업을 다시 켜기 전까지 쓰는 임시 메뉴 (도구모음 버튼은 다시 켜면 생긴다)
    unless @entry_ui
      @entry_ui=true
      Entry.commands.each { |c| UI.menu('Extensions').add_item(c) }
    end
  end
end

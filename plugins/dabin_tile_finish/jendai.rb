# encoding: UTF-8
require File.join(__dir__,'jendai_geometry')
module Dabin
  module TileFinish
    module Jendai
      extend self
      G=Geometry; J=JendaiGeometry
      PREF='DABIN_Jendai_v1'
      DEFAULTS={height:1050.0,depth:100.0,bridge:100.0,exclude:750.0,leg:50.0}.freeze
      def settings
        # Existing height/depth/bridge values are retained. Migrate the active
        # old exclusion mode to one shared width without changing the model.
        legacy_mode=Sketchup.read_default(PREF,'space','샤워')
        legacy_width=case legacy_mode
        when '없음'; 0.0
        when '욕조'; Sketchup.read_default(PREF,'bath',1600.0).to_f
        else; Sketchup.read_default(PREF,'shower',750.0).to_f
        end
        result=DEFAULTS.each_with_object({}) { |(k,v),h| h[k]=Sketchup.read_default(PREF,k.to_s,k==:exclude ? legacy_width : v).to_f }
        result.merge(side:'왼쪽',reserve_side:'오른쪽',jolly:Sketchup.read_default(PREF,'jolly','미사용'),cut:2.0)
      end
      def options
        s=settings; p=Partition.settings
        labels=['젠다이 | 높이 (mm)','젠다이 | 깊이 (mm)','젠다이 | 브릿지 두께 (mm)','젠다이 | 샤워·욕조 제외 폭 (mm)','젠다이 | 바닥까지 내려오는 부분 비율 (%)',
                '조적파티션 | 돌출 폭 (mm)','조적파티션 | 두께 (mm)','조적파티션 | 벽 끝에서 이격 (mm)','조적파티션 | 높이 기준']
        r=UI.inputbox(labels,DEFAULTS.keys.map { |k| s[k] }+Partition::DEFAULTS.keys.map { |k| p[k] },['','','','','','','','','젠다이 높이|타일 높이'],'젠다이 / 조적파티션 설정')
        return false unless r
        begin
          j=r[0,5].map { |v| Float(v) }
          raise ArgumentError unless j.all?(&:finite?) && j[0]>j[2] && j[1]>4 && j[2]>4 && j[3]>=0 && j[4]>0 && j[4]<100
          q=Partition.valid_settings(r[5,4])
        rescue ArgumentError,TypeError
          UI.messagebox('젠다이 높이·깊이·브릿지·비율 및 파티션 치수(폭 10~10000, 두께 10~1000, 이격 0~20000mm)를 확인하세요.'); return false
        end
        DEFAULTS.keys.zip(j).each { |k,v| Sketchup.write_default(PREF,k.to_s,v) }
        Partition::DEFAULTS.keys.zip(q).each { |k,v| Sketchup.write_default(Partition::PREF,k.to_s,v) }; true
      end
      def start(mode=:stone)
        m=Sketchup.active_model
        return UI.messagebox('그룹 편집을 종료하고 실행하세요.') if m.active_path
        m.select_tool(mode==:convert ? JollyTool.new : Tool.new(mode))
      end
      def points(faces,tr)
        faces.map { |f| f.map { |v| Geom::Point3d.new(v).transform(tr) } }
      end
      def populate(group,faces)
        faces.each do |poly|
          f=group.entities.add_face(poly.map { |v| Geom::Point3d.new(v) })
          raise '젠다이 면 생성 실패' unless f && f.valid?
          n=G.normal(poly); f.reverse! if n && f.normal.dot(Geom::Vector3d.new(n))<0
        end
        edges=group.entities.grep(Sketchup::Edge)
        raise '닫힌 젠다이 형상을 만들지 못했습니다.' if edges.empty? || edges.any? { |e| e.faces.size!=2 }
      end
      def cap_faces(dims,margin_left=0.0,margin_right=0.0)
        l,h,d=dims[0,3]; J.cap_faces(l,h,d,20.mm.to_f,10.mm.to_f,margin_left,margin_right)
      end
      def add_cap(group,faces)
        cap=group.entities.add_group; cap.name='인조대리석 상판 | 20T'; cap.set_attribute(PREF,'stone_cap',true)
        populate(cap,faces)
        mats=Sketchup.active_model.materials; mat=mats['인조대리석'] || mats['DABIN 인조대리석'] || mats.add('인조대리석')
        mat.color=Sketchup::Color.new(235,232,225) unless mat.texture
        cap.material=mat
        cap
      end
      def save(group,dims)
        group.set_attribute(PREF,'dims',dims); group.set_attribute(TileFinish::PREF,'generated',true)
      end
      class Tool < FinishTool
        def cursor_file; 'jendai_cursor.png'; end
        def initialize(mode=:stone); @mode=mode; end
        def activate
          @model=Sketchup.active_model; @target=@model.selection.to_a.select { |g| TileFinish.finish_master?(g) }.then { |a| a.size==1 ? a.first : nil }; @js=Jendai.settings; @s=TileFinish.settings; @datum=nil; @datum_pick=false; @preview=nil; @last=nil; @side=@js[:side]; @jolly=@mode==:jolly; @exclude=@js[:exclude]>0; @reserve_side=@js[:reserve_side]; status
        end
        def status
          Sketchup.set_status_text("젠다이 | 클릭: 생성 / Tab: 좌우(#{@side}) / S: 공간 제외(#{@exclude ? 'ON' : 'OFF'}) / D: 제외 방향(#{@reserve_side}) / J: 마감(#{@jolly ? '졸리컷' : '인조대리석'}) / B: 바닥 지정 / Esc: 취소",SB_PROMPT)
        end
        def pick_any(x,y,view)
          # FinishTool's datum mode permits picking generated tile surfaces too.
          old=@datum_pick; @datum_pick=true
          pick(x,y,view)
        ensure
          @datum_pick=old
        end
        def hit_wall_span(p,base,height,depth)
          n=p[:normal]; u=G.cross([0.0,0.0,1.0],n); anchor=p[:hit].dup; anchor[2]=base
          projections=p[:polys].flatten(1).map { |v| G.dot(G.sub(v,anchor),u) }
          low,high=projections.minmax
          # Detect end walls even if the wall is split into separate tile faces.
          # Sample near the shelf height, just on the room side of the wall.
          origin=G.add(anchor,G.mul(n,5.mm)); origin[2]=base+height-5.mm
          bounded=[false,false]
          [-1,1].each do |sgn|
            direction=G.mul(u,sgn)
            ray_origin=origin
            r=nil
            # A previously generated shelf/partition is not an end wall.
            24.times do
              r=@model.raytest([Geom::Point3d.new(ray_origin),Geom::Vector3d.new(direction)],true)
              break unless r && r[1].any? { |e| e.is_a?(Sketchup::Group) && (e.get_attribute(PREF,'dims') || e.get_attribute(Partition::PREF,'dimensions_mm') || e.get_attribute(Join::PREF,'boxes')) }
              ray_origin=G.add(r[0].to_a,G.mul(direction,0.5.mm.to_f)); r=nil
            end
            next unless r && r[1].last.is_a?(Sketchup::Face)
            # Only accept perpendicular vertical end walls, not nearby fixtures' horizontal faces.
            tr=Geom::Transformation.new; r[1][0...-1].each { |e| tr=tr*e.transformation if e.respond_to?(:transformation) }
            mesh=r[1].last.mesh(0); pts=mesh.points.map { |v| v.transform(tr).to_a.map(&:to_f) }
            nn=mesh.polygons.lazy.map { |poly| G.normal(poly.map { |i| pts[i.abs-1] }) }.find { |v| v }
            next unless nn && G.dot(nn,u).abs>0.98
            x=G.dot(G.sub(r[0].to_a,anchor),u)
            next if x.abs>20000.mm || x*sgn<=0
            sgn<0 ? low=x : high=x
            bounded[sgn<0 ? 0 : 1]=true
          end
          [anchor,u,low,high,bounded]
        end
        def build(p)
          return nil unless p && p[:kind]==:wall
          base=@datum || detect_floor(p)
          return nil unless base
          height=@js[:height].to_f.mm; depth=@js[:depth].to_f.mm; bridge=@js[:bridge].to_f.mm
          anchor,u,lo,hi,bounded=hit_wall_span(p,base,height,depth)
          reserve=@exclude ? @js[:exclude].to_f.mm : 0.0
          span=hi-lo; wall_lo=lo; wall_hi=hi
          layout=J.span_layout(lo,hi,reserve,@reserve_side,@js[:leg].to_f/100.0,10.mm)
          return nil unless layout
          lo,hi,len,leg=layout
          cut=@jolly ? @js[:cut].to_f.mm : 0.0
          dims=[len.to_f,height.to_f,depth.to_f,bridge.to_f,leg.to_f,@side,cut.to_f]
          faces=J.faces(*dims)
          # Wall-side and abutting end walls stay flush. Free ends overhang up to 10mm.
          margins=[bounded[0] ? [lo-wall_lo,10.mm].min.to_f : 10.mm.to_f,bounded[1] ? [wall_hi-hi,10.mm].min.to_f : 10.mm.to_f].map { |v| [0.0,v].max }
          cap=@jolly ? [] : Jendai.cap_faces(dims,*margins)
          o=G.add(anchor,G.mul(u,lo))
          tr=Geom::Transformation.axes(Geom::Point3d.new(o),Geom::Vector3d.new(u),Geom::Vector3d.new(p[:normal]),Z_AXIS)
          {dims:dims,faces:faces,tr:tr,cap:cap,margins:margins,body_world:Jendai.points(faces,tr),cap_world:Jendai.points(cap,tr),world:Jendai.points(faces+cap,tr),span:span,reserve:reserve,master:TileFinish.finish_master?(p[:root]) ? p[:root] : nil}
        rescue StandardError=>e
          puts "젠다이 preview: #{e.message}"; nil
        end
        def onMouseMove(flags,x,y,view)
          @last=[x,y]; p=pick_any(x,y,view); @preview=@datum_pick ? nil : build(p)
          view.tooltip=if @datum_pick
            '완성 바닥면 클릭: 기준 높이 지정'
          elsif @preview
            "벽 #{(@preview[:span]*25.4).round}mm - 제외 #{(@preview[:reserve]*25.4).round}mm = 젠다이 #{(@preview[:dims][0]*25.4).round}mm | #{@jolly ? '졸리컷' : '인조대리석 20T'} | 제외 #{@reserve_side} / 기둥 #{@side} | #{(@preview[:master] || @target) ? '타일 그룹에 추가' : '새 마감 그룹'}"
          else
            '벽 길이·바닥 기준·제외 폭 확인 (남는 길이가 없으면 생성하지 않음) / B: 바닥 지정'
          end
          view.invalidate
        end
        def refresh(view); @last ? onMouseMove(0,*@last,view) : view.invalidate; status; end
        def onKeyDown(key,repeat,flags,view)
          return true if repeat>1 && [9,66,74,83,68].include?(key)
          case key
          when 9; @side=@side=='왼쪽' ? '오른쪽' : '왼쪽'
          when 74,106; @jolly=!@jolly
          when 83,115; @exclude=!@exclude && @js[:exclude]>0
          when 68,100; @reserve_side=@reserve_side=='왼쪽' ? '오른쪽' : '왼쪽'
          when 66,98; @datum_pick=!@datum_pick; @datum=nil if @datum_pick
          else; return false
          end
          refresh(view); true
        end
        def onKeyUp(*args); false; end
        def onReturn(view); end
        def onCancel(reason,view); @preview=nil; @datum=nil; @datum_pick=false; @last=nil; status; view.invalidate; end
        def getMenu(menu,*args)
          view=@model.active_view
          menu.add_item('젠다이 좌우 반전 (Tab)') { @side=@side=='왼쪽' ? '오른쪽' : '왼쪽'; refresh(view) }
          menu.add_item('공간 제외 방향 반전 (D)') { @reserve_side=@reserve_side=='왼쪽' ? '오른쪽' : '왼쪽'; refresh(view) }
          menu.add_item('공간 제외 전환 (S)') { @exclude=!@exclude && @js[:exclude]>0; refresh(view) }
          menu.add_item('졸리컷 / 인조대리석 전환 (J)') { @jolly=!@jolly; refresh(view) }
          menu.add_item('바닥 기준 지정 (B)') { @datum_pick=true; refresh(view) }
          menu.add_item('젠다이 설정') { if Jendai.options; @js=Jendai.settings; @exclude=@js[:exclude]>0; end; refresh(view) }
        end
        def draw(view)
          return unless @preview
          world=@preview[:world]
          [[@preview[:body_world],Sketchup::Color.new(35,190,205,100)],[@preview[:cap_world],Sketchup::Color.new(245,225,170,180)]].each do |polys,color|
            next if polys.empty?
            tris=polys.flat_map { |poly| J.triangles(poly.map(&:to_a)).flatten(1).map { |v| Geom::Point3d.new(v) } }
            view.drawing_color=color; view.draw(GL_TRIANGLES,tris)
          end
          lines=world.flat_map { |poly| poly.each_index.flat_map { |i| [poly[i],poly[(i+1)%poly.size]] } }
          view.drawing_color=Sketchup::Color.new(15,125,155); view.line_width=2; view.draw(GL_LINES,lines)
        rescue StandardError=>e; puts "젠다이 draw: #{e.message}"
        end
        def getExtents
          bb=Geom::BoundingBox.new; bb.add(@model.bounds); @preview[:world].flatten.each { |p| bb.add(p) } if @preview; bb
        end
        def onLButtonDown(flags,x,y,view)
          p=pick_any(x,y,view)
          if @datum_pick
            if p && p[:kind]==:floor; @datum=p[:bounds][0][2]; @datum_pick=false; refresh(view); else; UI.beep; end
            return
          end
          v=build(p); return UI.beep unless v
          started=false
          begin
            @model.start_operation('젠다이 생성',true); started=true
            master=v[:master] || @target
            if master && TileFinish.finish_master?(master)
              raise '타일 그룹이 잠겨 있습니다.' if master.locked?
              master.make_unique
              TileFinish.mark_master(master)
            else
              master=TileFinish.mark_master(@model.entities.add_group)
            end
            group=master.entities.add_group; group.name='ㄱ자 젠다이'; group.transformation=master.transformation.inverse * v[:tr]
            Jendai.populate(group,v[:faces]); Jendai.add_cap(group,v[:cap]) unless v[:cap].empty?; group.set_attribute(PREF,'cap_margins',v[:margins]); Jendai.save(group,v[:dims]); (group.set_attribute(PREF,'long',true); group.set_attribute(PREF,'shower',v[:shower].to_f)) if v[:long]; Join.merge(master,group); @model.commit_operation; started=false
            @model.selection.clear; @model.selection.add(master); @preview=nil; view.invalidate
          rescue StandardError=>e
            @model.abort_operation if started; UI.messagebox("젠다이 생성 실패: #{e.message}")
          end
        end
      end
      class JollyTool
        # 실행 중 마우스: 기본 화살표 + 오른쪽 아래 이 루비 아이콘
        def cursor_file; 'jolly_cursor.png'; end
        def onSetCursor
          h = self.class.instance_variable_get(:@dabin_cur) || self.class.instance_variable_set(:@dabin_cur, {})
          f = cursor_file
          unless h.key?(f)
            ic = File.join(File.dirname(__FILE__), f)
            h[f] = File.exist?(ic) ? UI.create_cursor(ic, 2, 2) : false
          end
          UI.set_cursor(h[f]) if h[f]
        end
        def activate; @model=Sketchup.active_model; @hover=nil; Sketchup.set_status_text('졸리컷 | 생성한 젠다이·파티션을 클릭: 마감 전환',SB_PROMPT); end
        def pick(x,y,view)
          ph=view.pick_helper; ph.do_pick(x,y,0)
          (0...ph.count).each do |i|
            path=ph.path_at(i)
            next unless path
            idx=path.index { |e| e.is_a?(Sketchup::Group) && (e.get_attribute(PREF,'dims') || e.get_attribute(Join::PREF,'boxes')) }
            next unless idx
            chain=path[0..idx]
            return chain if chain.all? { |e| e.is_a?(Sketchup::Group) && e.valid? }
          end
          nil
        end
        def onMouseMove(flags,x,y,view); @hover=pick(x,y,view); view.tooltip=@hover ? '클릭: 졸리컷 / 인조대리석 전환' : '젠다이·파티션 그룹을 선택하세요'; view.invalidate; end
        def draw(view)
          return unless @hover && @hover.all?(&:valid?)
          tr=Geom::Transformation.new
          @hover[0...-1].each { |g| tr=tr*g.transformation }
          b=@hover.last.bounds; pts=[[0,1],[0,2],[0,4],[1,3],[1,5],[2,3],[2,6],[3,7],[4,5],[4,6],[5,7],[6,7]].flat_map { |a,c| [b.corner(a).transform(tr),b.corner(c).transform(tr)] }
          view.drawing_color=Sketchup::Color.new(240,145,30); view.line_width=2; view.draw(GL_LINES,pts)
        end
        def deactivate(view); view.invalidate; end
        def onLButtonDown(flags,x,y,view)
          chain=pick(x,y,view); return UI.beep unless chain
          started=false
          begin
            @model.start_operation('졸리컷 전환',true); started=true
            chain.size.times do |i|
              chain=pick(x,y,view); raise '젠다이 경로를 찾을 수 없습니다.' unless chain && chain[i]
              raise '잠긴 그룹입니다.' if chain[i].locked?
              chain[i].make_unique
            end
            chain=pick(x,y,view); raise '젠다이 경로를 찾을 수 없습니다.' unless chain
            g=chain.last
            if g.get_attribute(Join::PREF,'boxes')
              Join.rebuild(g,Join.boxes(g),Join.cut(g)>0 ? 0.0 : 2.mm.to_f)
              @model.commit_operation; started=false; @hover=nil; view.invalidate; return
            end
            dims=g.get_attribute(PREF,'dims').dup; dims[6]=dims[6].to_f>0 ? 0.0 : Jendai.settings[:cut].to_f.mm.to_f
            faces=J.faces(*dims)
            # Preserve group transform and group material. Per-face UV mapping is not retained.
            old=g.entities.grep(Sketchup::Face).map { |f| [f.normal,f.material,f.back_material] }
            g.entities.clear!; Jendai.populate(g,faces)
            Jendai.add_cap(g,Jendai.cap_faces(dims,*g.get_attribute(PREF,'cap_margins',[0.0,0.0]))) if dims[6].to_f==0
            g.entities.grep(Sketchup::Face).each do |f|
              match=old.max_by { |n,_,_| n.dot(f.normal) }; next unless match
              f.material=match[1] if match[1]; f.back_material=match[2] if match[2]
            end
            Jendai.save(g,dims); @model.commit_operation; started=false; @hover=nil; view.invalidate
          rescue StandardError=>e
            @model.abort_operation if started; UI.messagebox("졸리컷 실패: #{e.message}")
          end
        end
      end
    end
  end
end

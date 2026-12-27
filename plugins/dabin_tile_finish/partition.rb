# encoding: UTF-8
require File.join(__dir__,'partition_geometry')
module Dabin
  module TileFinish
    module Partition
      extend self
      P=PartitionGeometry
      G=Geometry
      PREF='DABIN_Partition_v1'
      DEFAULTS={width:750.0,thickness:100.0,offset:750.0,height_mode:'타일 높이'}.freeze
      def settings
        DEFAULTS.each_with_object({}) { |(k,v),h| h[k]=Sketchup.read_default(PREF,k.to_s,v) }
      end
      def valid_settings(r)
        w,t,o=r[0,3].map { |v| Float(v) }
        raise ArgumentError unless [w,t,o].all?(&:finite?) && w>=10 && w<=10000 && t>=10 && t<=1000 && o>=0 && o<=20000 && ['젠다이 높이','타일 높이'].include?(r[3])
        [w,t,o,r[3]]
      end
      def start
        m=Sketchup.active_model
        return UI.messagebox('그룹 편집을 종료하고 실행하세요.') if m.active_path
        m.select_tool(Tool.new)
      end
      class Tool < Jendai::Tool
        def cursor_file; 'partition_cursor.png'; end
        def activate
          @model=Sketchup.active_model
          a=@model.selection.to_a.select { |g| TileFinish.finish_master?(g) }
          @target=a.size==1 ? a.first : nil
          @js=Jendai.settings; @ps=Partition.settings; @s=TileFinish.settings
          @datum=nil; @datum_pick=false; @preview=nil; @last=nil; @side='오른쪽'; @cursor=false; @jolly=true
          status
        end
        def status
          Sketchup.set_status_text("조적파티션 | 클릭: 생성 / Tab: 좌우(#{@side}) / M: #{@cursor ? '마우스 위치' : '벽 끝 기준'} / H: #{@ps[:height_mode]} / J: 졸리컷(#{@jolly ? 'ON' : 'OFF'}) / B: 바닥 지정 / Esc: 취소",SB_PROMPT)
        end
        # 졸리컷 젠다이의 앞면은 모서리를 2mm 깎아서 바닥에서 2mm 떠 있다.
        # 그 면에서는 바닥이 '면 아래 끝보다 밑'이라 못 찾았다 → 면 아래 끝을 깎은 만큼 내려 보고 다시 찾는다
        def detect_floor(p)
          z=super
          return z if z
          lo,hi=p[:bounds]
          super(p.merge(bounds:[[lo[0],lo[1],lo[2]-5.mm.to_f],hi]))
        end
        def build(p)
          return nil unless p && p[:kind]==:wall
          base=@datum || detect_floor(p); return nil unless base
          available=p[:bounds][1][2]-base
          height=P.height(@ps[:height_mode],@js[:height].to_f.mm.to_f,@s[:height].to_f.mm.to_f,available)
          return nil unless height && height>1.mm
          w=@ps[:width].to_f.mm.to_f; t=@ps[:thickness].to_f.mm.to_f
          anchor,u,lo,hi,_=hit_wall_span(p,base,[height,100.mm].max,w)
          x=P.position(lo,hi,@ps[:offset].to_f.mm.to_f,t,@side,@cursor ? 0.0 : nil)
          return nil unless x
          o=G.add(anchor,G.mul(u,x)); tr=Geom::Transformation.axes(Geom::Point3d.new(o),Geom::Vector3d.new(u),Geom::Vector3d.new(p[:normal]),Z_AXIS)
          boxes=JoinGeometry.partition(t,w,height); cut=@jolly ? 2.mm.to_f : 0.0; faces=JoinGeometry.faces(boxes,cut); world=Jendai.points(faces,tr)
          {boxes:boxes,cut:cut,faces:faces,tr:tr,world:world,body_world:world,cap_world:[],span:hi-lo,height:height,width:w,thickness:t,master:TileFinish.finish_master?(p[:root]) ? p[:root] : nil}
        rescue StandardError=>e
          puts "조적파티션 preview: #{e.message}"; nil
        end
        def onMouseMove(flags,x,y,view)
          @last=[x,y]; p=pick_any(x,y,view); @preview=@datum_pick ? nil : build(p)
          view.tooltip=if @datum_pick
            '완성 바닥면 클릭: 기준 높이 지정'
          elsif @preview
            "조적파티션 | 폭 #{(@preview[:width]*25.4).round} × 두께 #{(@preview[:thickness]*25.4).round} × 높이 #{(@preview[:height]*25.4).round} mm | #{@side} / #{@cursor ? '마우스 기준' : '벽 끝 기준'}"
          else
            '수직 벽 선택 / 바닥 기준 및 벽 길이·이격 폭 확인 / M: 마우스 위치 / B: 바닥 지정'
          end
          view.invalidate
        end
        def onKeyDown(key,repeat,flags,view)
          return true if repeat>1 && [9,77,72,66,74].include?(key)
          case key
          when 9; @side=@side=='왼쪽' ? '오른쪽' : '왼쪽'
          when 77,109; @cursor=!@cursor
          when 72,104; @ps[:height_mode]=@ps[:height_mode]=='젠다이 높이' ? '타일 높이' : '젠다이 높이'
          when 74,106; @jolly=!@jolly
          when 66,98; @datum_pick=!@datum_pick; @datum=nil if @datum_pick
          else; return false
          end
          refresh(view); true
        end
        def getMenu(menu,*args)
          view=@model.active_view
          menu.add_item('좌우 반전 (Tab)') { @side=@side=='왼쪽' ? '오른쪽' : '왼쪽'; refresh(view) }
          menu.add_item('벽 끝 / 마우스 위치 전환 (M)') { @cursor=!@cursor; refresh(view) }
          menu.add_item('젠다이 / 타일 높이 전환 (H)') { @ps[:height_mode]=@ps[:height_mode]=='젠다이 높이' ? '타일 높이' : '젠다이 높이'; refresh(view) }
          menu.add_item('졸리컷 적용 / 해제 (J)') { @jolly=!@jolly; refresh(view) }
          menu.add_item('바닥 기준 지정 (B)') { @datum_pick=true; refresh(view) }
          menu.add_item('젠다이·조적파티션 설정') { if Jendai.options; @js=Jendai.settings; @ps=Partition.settings; @s=TileFinish.settings; end; refresh(view) }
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
            @model.start_operation('조적파티션 생성',true); started=true
            master=v[:master] || @target
            if master && TileFinish.finish_master?(master)
              raise '타일 그룹이 잠겨 있습니다.' if master.locked?
              master.make_unique; TileFinish.mark_master(master)
            else
              master=TileFinish.mark_master(@model.entities.add_group)
            end
            group=master.entities.add_group; group.name='조적파티션'; group.transformation=master.transformation.inverse*v[:tr]
            Join.rebuild(group,v[:boxes],v[:cut])
            group.set_attribute(PREF,'dimensions_mm',[v[:width],v[:thickness],v[:height]].map { |n| n*25.4 })
            group=Join.merge(master,group)
            @model.commit_operation; started=false
            @model.selection.clear; @model.selection.add(master); @preview=nil; view.invalidate
          rescue StandardError=>e
            @model.abort_operation if started; UI.messagebox("조적파티션 생성 실패: #{e.message}")
          end
        end
      end
    end
  end
end

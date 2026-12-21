# encoding: UTF-8
require File.join(__dir__,'join_geometry')
module Dabin
  module TileFinish
    module Join
      extend self
      G=Geometry; Q=JoinGeometry; PREF='DABIN_JoinedFinish_v1'
      def boxes(g)
        raw=g.get_attribute(PREF,'boxes')
        return raw.each_slice(6).map { |r| [r[0,3],r[3,3]] } if raw && raw.size%6==0
        d=g.get_attribute(Jendai::PREF,'dims'); return Q.jendai(d) if d
        p=g.get_attribute(Partition::PREF,'dimensions_mm'); return Q.partition(p[1].to_f.mm.to_f,p[0].to_f.mm.to_f,p[2].to_f.mm.to_f) if p
        nil
      end
      def transformed(bs,tr)
        bs.map do |b|
          ps=[0,1].repeated_permutation(3).map { |ix| Geom::Point3d.new(3.times.map { |i| b[ix[i]][i] }).transform(tr).to_a.map(&:to_f) }
          lo,hi=G.bounds([ps]); return nil unless ps.all? { |v| 3.times.all? { |i| (v[i]-lo[i]).abs<1e-5 || (v[i]-hi[i]).abs<1e-5 } }
          [lo.map { |x| Q.coord(x) },hi.map { |x| Q.coord(x) }]
        end
      end
      def cut(g)
        c=g.get_attribute(PREF,'cut'); return c.to_f unless c.nil?
        d=g.get_attribute(Jendai::PREF,'dims'); d ? d[6].to_f : 0.0
      end
      def rebuild(g,bs,c)
        f=Q.faces(bs,c); raise '결합 입체 형상 오류' unless Q.volume(f)>0
        # Save face materials by direction before replacing the body. Keep stone-cap child groups.
        mats=g.entities.grep(Sketchup::Face).map { |x| [x.normal,x.material,x.back_material] }
        old=g.entities.grep(Sketchup::Edge)+g.entities.grep(Sketchup::Face); g.entities.erase_entities(old) unless old.empty?
        # Mesh import avoids automatic face interference during incremental add_face.
        pts=f.flatten(1).uniq
        mesh=Geom::PolygonMesh.new(pts.size,f.size)
        ids={}; pts.each { |p| ids[p]=mesh.add_point(Geom::Point3d.new(p)) }
        f.each do |poly|
          expanded=poly.each_index.flat_map do |i|
            a=poly[i]; b=poly[(i+1)%poly.size]; d=G.sub(b,a); l=G.dot(d,d)
            [a]+pts.filter_map { |p| t=G.dot(G.sub(p,a),d)/l; [t,p] if t>1e-6 && t<1-1e-6 && G.norm(G.sub(p,G.add(a,G.mul(d,t))))<2e-6 }.sort_by(&:first).map(&:last)
          end
          mesh.add_polygon(expanded.map { |p| ids[p] })
        end
        g.entities.add_faces_from_mesh(mesh,0)
        # Delete real coplanar seams, not merely hide them.
        seams=g.entities.grep(Sketchup::Edge).select { |e| e.faces.size==2 && e.faces[0].normal.dot(e.faces[1].normal)>0.999999 }
        g.entities.erase_entities(seams) unless seams.empty?
        edges=g.entities.grep(Sketchup::Edge)
        raise '닫힌 결합 형상을 생성하지 못했습니다. 기존 모델은 유지됩니다.' if edges.empty? || edges.any? { |e| e.faces.size!=2 }
        g.entities.grep(Sketchup::Face).each do |x|
          m=mats.max_by { |n,_,_| n.dot(x.normal) }; next unless m
          x.material=m[1] if m[1]; x.back_material=m[2] if m[2]
        end
        g.set_attribute(PREF,'boxes',bs.flatten); g.set_attribute(PREF,'cut',c); g.set_attribute(TileFinish::PREF,'generated',true)
        g
      end
      def contains_jendai?(g); !!g.get_attribute(Jendai::PREF,'dims'); end
      def trim_cap(g,bs)
        dims=g.get_attribute(Jendai::PREF,'dims'); return unless dims
        cap=g.entities.grep(Sketchup::Group).find { |x| x.get_attribute(Jendai::PREF,'stone_cap') }; return unless cap
        l,h,d=dims[0,3]; margins=g.get_attribute(Jendai::PREF,'cap_margins',[0.0,0.0]).dup
        raw=Q.jendai(dims); other=bs.reject { |b| raw.any? { |r| 2.times.all? { |j| 3.times.all? { |i| (b[j][i]-r[j][i]).abs<1e-5 } } } }
        other.each do |b|
          next unless b[0][2]<h+20.mm && b[1][2]>h && b[0][1]<d+10.mm && b[1][1]>0
          margins[0]=0.0 if b[0][0]<0 && b[1][0]>=-1e-5
          margins[1]=0.0 if b[1][0]>l && b[0][0]<=l+1e-5
        end
        return if margins==g.get_attribute(Jendai::PREF,'cap_margins',[0.0,0.0])
        cap.make_unique; cap.entities.clear!; Jendai.populate(cap,Jendai.cap_faces(dims,*margins)); g.set_attribute(Jendai::PREF,'cap_margins',margins)
      end
      # Prefer retaining the jendai group and its stone cap. Direct siblings only;
      # unrelated tile meshes are deliberately never unioned.
      def merge(master,group,preferred_cut=nil)
        group.make_unique
        loop do
          a=boxes(group); break unless a
          hit=nil
          master.entities.grep(Sketchup::Group).each do |other|
            next if other==group || other.locked? || !boxes(other)
            # Do not fuse two separate jendai units/caps.
            next if contains_jendai?(group) && contains_jendai?(other)
            b=transformed(boxes(other),group.transformation.inverse*other.transformation)
            next unless b && Q.connected?(a,b)
            hit=[other,b]; break
          end
          break unless hit
          other,b=hit; other.make_unique
          c=preferred_cut.nil? ? [cut(group),cut(other)].max : preferred_cut
          if contains_jendai?(other)
            b2=transformed(a,other.transformation.inverse*group.transformation); raise '접합 좌표 오류' unless b2
            all=boxes(other)+b2; rebuild(other,all,c); trim_cap(other,all); group.erase!; group=other
          else
            all=a+b; rebuild(group,all,c); trim_cap(group,all); other.erase!
          end
          group.name='DABIN 젠다이·조적파티션 일체형' if contains_jendai?(group)
        end
        group
      end
      def repair
        m=Sketchup.active_model; return UI.messagebox('그룹 편집을 종료하세요.') if m.active_path
        masters=m.selection.to_a.select { |g| TileFinish.finish_master?(g) }
        return UI.messagebox('기존 타일·젠다이 마감 그룹을 선택하세요.') if masters.empty?
        started=false
        begin
          m.start_operation('기존 접합부 통합',true); started=true
          masters.each do |master|
            raise '잠긴 마감 그룹입니다.' if master.locked?
            master.make_unique
            master.entities.grep(Sketchup::Group).each do |g|
              next unless g.valid? && !g.locked? && boxes(g) && !contains_jendai?(g)
              g.make_unique
              rebuild(g,boxes(g),2.mm.to_f) unless g.get_attribute(PREF,'boxes')
              merge(master,g)
            end
          end
          m.commit_operation; started=false
        rescue StandardError=>e
          m.abort_operation if started; UI.messagebox("접합부 통합 실패: #{e.message}")
        end
      end
    end
  end
end

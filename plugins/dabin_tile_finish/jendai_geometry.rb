# encoding: UTF-8
module Dabin
  module TileFinish
    module JendaiGeometry
      extend self
      EPS=1e-8
      # Automatic wall span only: reserve one end, then split the remainder.
      def span_layout(lo,hi,reserve,reserve_side,ratio,min_length=0.0)
        return nil unless [lo,hi,reserve,ratio,min_length].all? { |v| v.finite? }
        return nil unless reserve>=0 && ratio>0 && ratio<1
        reserve_side=='왼쪽' ? lo+=reserve : hi-=reserve
        len=hi-lo
        return nil unless len>min_length
        [lo,hi,len,len*ratio]
      end
      def cross2(a,b,c); (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]); end
      def profile(l,h,b,leg,side)
        p=[[0.0,0.0],[leg,0.0],[leg,h-b],[l,h-b],[l,h],[0.0,h]]
        p=p.map { |x,z| [l-x,z] }.reverse if side=='오른쪽'
        p
      end
      def unit2(a,b)
        dx=b[0]-a[0]; dz=b[1]-a[1]; len=Math.hypot(dx,dz); [dx/len,dz/len]
      end
      def clean3(p); p.each_with_object([]) { |v,a| a << v unless a.last==v }.tap { |a| a.pop if a.first==a.last }; end
      def ring(p,y); p.map { |x,z| [x,y,z] }; end
      # Each convex profile corner has two vertices on the chamfer ring; concave corners are left intact.
      def rings(p,c)
        outer=[]; inner=[]
        p.each_with_index do |v,i|
          a=p[i-1]; b=p[(i+1)%p.size]; u=unit2(a,v); w=unit2(v,b)
          # Orthogonal profile: intersection of the two inward offset lines.
          q=[v[0]-c*(u[1]+w[1]),v[1]+c*(u[0]+w[0])]
          if cross2(a,v,b)>0
            outer << [v[0]-c*u[0],v[1]-c*u[1]] << [v[0]+c*w[0],v[1]+c*w[1]]
            inner << q << q
          else
            outer << v; inner << q
          end
        end
        [outer,inner]
      end
      def sides(a,b)
        a.each_index.map { |i| j=(i+1)%a.size; clean3([a[i],b[i],b[j],a[j]]) }.select { |p| p.size>=3 }
      end
      def faces(l,h,d,b,leg,side,c=0.0)
        raise ArgumentError,'젠다이 치수를 확인하세요.' unless l>0 && d>0 && b>0 && h>b && leg>0 && leg<l && c>=0
        raise ArgumentError,'졸리컷에 비해 치수가 너무 작습니다.' if c>0 && [d,b,leg,l-leg,h-b].min<=2*c
        p=profile(l,h,b,leg,side)
        if c==0
          a=ring(p,0.0); f=ring(p,d); return [a,f.reverse]+sides(a,f)
        end
        o,i=rings(p,c)
        a=ring(o,0.0); m=ring(o,d-c); f=ring(i,d)
        [a,clean3(f).reverse]+sides(a,m)+sides(m,f)
      end
      # Closed rectangular top, flush to back wall, overhang on front and free ends.
      def cap_faces(l,h,d,t,o,left=0.0,right=0.0)
        raise ArgumentError,'상판 치수 오류' unless [l,h,d,t].all? { |v| v>0 && v.finite? } && [o,left,right].all? { |v| v>=0 && v.finite? }
        x0=-left; x1=l+right; y1=d+o
        a=[[x0,0.0,h],[x0,y1,h],[x1,y1,h],[x1,0.0,h]]
        b=a.map { |x,y,z| [x,y,z+t] }
        [a,b.reverse]+sides(a,b)
      end
      # Ear clipping for concave front/back polygons, fan for convex side faces.
      def triangles(poly)
        return [poly] if poly.size==3
        n=Geometry.normal(poly); return [] unless n
        axis=(0..2).max_by { |i| n[i].abs }; axes=(0..2).to_a-[axis]
        p=poly.map { |v| axes.map { |i| v[i] } }
        area=p.each_index.sum { |i| a=p[i]; b=p[(i+1)%p.size]; a[0]*b[1]-a[1]*b[0] }
        sign=area>0 ? 1 : -1; ids=(0...p.size).to_a; out=[]
        while ids.size>3
          ear=ids.each_index.find do |j|
            a,b,c=ids[j-1],ids[j],ids[(j+1)%ids.size]
            next false unless cross2(p[a],p[b],p[c])*sign>EPS
            ids.none? { |k| ![a,b,c].include?(k) && [cross2(p[a],p[b],p[k]),cross2(p[b],p[c],p[k]),cross2(p[c],p[a],p[k])].all? { |v| v*sign>=-EPS } }
          end
          raise '미리보기 삼각분할 실패' unless ear
          out << [poly[ids[ear-1]],poly[ids[ear]],poly[ids[(ear+1)%ids.size]]]; ids.delete_at(ear)
        end
        out << ids.map { |j| poly[j] }; out
      end
    end
  end
end

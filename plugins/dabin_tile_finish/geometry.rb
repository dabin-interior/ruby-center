# encoding: UTF-8
module Dabin
  module TileFinish
    module Geometry
      extend self
      EPS = 1.0e-7
      SNAP = 0.0001 # inches
      def add(a,b); a.zip(b).map { |x,y| x+y }; end
      def sub(a,b); a.zip(b).map { |x,y| x-y }; end
      def mul(a,s); a.map { |x| x*s }; end
      def dot(a,b); a.zip(b).sum { |x,y| x*y }; end
      def cross(a,b); [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]; end
      def norm(a); Math.sqrt(dot(a,a)); end
      def unit(a); n=norm(a); n>EPS ? mul(a,1.0/n) : nil; end
      def key(p); p.map { |v| (v/SNAP).round }; end
      def edge_key(a,b); [key(a),key(b)].sort; end
      def normal(poly)
        return nil if poly.size<3
        u = [0.0,0.0,0.0]
        (1...poly.size-1).each { |i| u=add(u,cross(sub(poly[i],poly[0]),sub(poly[i+1],poly[0]))) }
        unit(u)
      end
      def clean(poly)
        r=[]
        poly.each { |p| r << p if r.empty? || norm(sub(p,r[-1]))>EPS }
        r.pop if r.size>1 && norm(sub(r[0],r[-1]))<=EPS
        r
      end
      def clip(poly,z,above)
        return poly unless z
        out=[]
        poly.each_with_index do |b,i|
          a=poly[i-1]
          ai=above ? a[2]>=z-EPS : a[2]<=z+EPS
          bi=above ? b[2]>=z-EPS : b[2]<=z+EPS
          if ai != bi && (b[2]-a[2]).abs>EPS
            p=add(a,mul(sub(b,a),(z-a[2])/(b[2]-a[2])))
            p[2]=z
            out << p
          end
          out << b if bi
        end
        clean(out)
      end
      # 넓이가 없는 납작한 세모(세 점이 한 줄)를 없앤다: 그 긴 변을 같이 쓰는 이웃 세모를 가운데 점에서 둘로 나눈다.
      # (그냥 버리면 이웃과 변이 어긋나서 닫힌 덩어리가 되지 않는다)
      def repair(tris)
        tris=tris.map { |t| t.dup }
        200.times do
          i=tris.index { |t| t.size==3 && normal(t).nil? }
          break unless i
          t=tris.delete_at(i)
          ks=t.map { |v| key(v) }
          next if ks.uniq.size<3
          # 가운데 점: 나머지 두 점 사이에 놓인 점
          mid=(0..2).find { |k| a=t[k-1]; c=t[(k+1)%3]; dot(sub(t[k],a),sub(t[k],c))<0 }
          next unless mid
          b=t[mid]; a=t[mid-1]; c=t[(mid+1)%3]
          ka=key(a); kc=key(c)
          j=tris.index { |q| q.size==3 && (kq=q.map { |v| key(v) }; kq.include?(ka) && kq.include?(kc)) }
          next unless j
          q=tris.delete_at(j)
          # 이웃 세모의 돌아가는 방향을 그대로 지킨다
          ia=q.index { |v| key(v)==ka }; ic=q.index { |v| key(v)==kc }
          d=q[3-ia-ic]
          if (ia+1)%3==ic
            tris << [a,b,d] << [b,c,d]
          else
            tris << [c,b,d] << [b,a,d]
          end
        end
        tris
      end
      def polygons(polys, n, low=nil, high=nil)
        polys.filter_map do |poly|
          p=clip(clip(poly,low,true),high,false)
          pn=normal(p)
          next unless pn
          dot(pn,n)<0 ? p.reverse : p
        end
      end
      def boundary(polys)
        edges={}
        polys.each do |poly|
          poly.each_with_index do |a,i|
            b=poly[(i+1)%poly.length]
            k=edge_key(a,b)
            next if k[0]==k[1]
            if edges.key?(k); edges.delete(k); else; edges[k]=[a,b]; end
          end
        end
        edges.values
      end
      def vertical_edges(polys)
        boundary(polys).select { |a,b| Math.hypot(a[0]-b[0],a[1]-b[1]) < SNAP*5 && (a[2]-b[2]).abs>SNAP }
      end
      def on_vertical?(p,e)
        a,b=e
        Math.hypot(p[0]-a[0],p[1]-a[1])<SNAP*5 && p[2]>=[a[2],b[2]].min-SNAP*5 && p[2]<=[a[2],b[2]].max+SNAP*5
      end
      def miter_vector(p,n,own,neighbors,t)
        return mul(n,t) unless own.any? { |e| on_vertical?(p,e) }
        candidates=neighbors.select { |h| h[:edges].any? { |e| on_vertical?(p,e) } }.map { |h| h[:normal] }
        candidates.select! { |nn| dot(n,nn).abs < 0.85 }
        return mul(n,t) unless candidates.size==1
        nn=candidates.first
        # Intersection of the two equal-distance offset planes.
        mul(add(n,nn),t/(1.0+dot(n,nn)))
      end
      def shell(polys,n,t,neighbors=[])
        own=vertical_edges(polys)
        shifted={}
        off=lambda { |p| shifted[key(p)] ||= add(p,miter_vector(p,n,own,neighbors,t)) }
        result=[]
        polys.each do |p|
          result << p.reverse
          result << p.map { |v| off.call(v) }
        end
        boundary(polys).each do |a,b|
          result << [a,b,off.call(b),off.call(a)]
        end
        result
      end
      def triangles(poly)
        (1...poly.size-1).filter_map do |i|
          t=[poly[0],poly[i],poly[i+1]]
          normal(t) ? t : nil
        end
      end
      def contains_xy?(poly,pt)
        # Face mesh consists of triangles; boundary-inclusive point test.
        triangles(poly).any? do |tri|
          signs=tri.each_with_index.map do |a,i|
            b=tri[(i+1)%3]
            (b[0]-a[0])*(pt[1]-a[1])-(b[1]-a[1])*(pt[0]-a[0])
          end
          signs.all? { |v| v>=-EPS } || signs.all? { |v| v<=EPS }
        end
      end
      def adjacent_floor?(wall,floor,offsets,tol)
        z=floor[:bounds][0][2]
        lo,hi=wall[:bounds]
        return false if z<lo[2]-tol || z>=hi[2]-EPS || z>wall[:hit][2]+tol
        offsets.any? do |d|
          pt=add(wall[:hit],mul(wall[:normal],d))
          floor[:polys].any? { |poly| contains_xy?(poly,pt) }
        end
      end
      def bounds(polys)
        pts=polys.flatten(1)
        [3.times.map { |i| pts.map { |p| p[i] }.min },3.times.map { |i| pts.map { |p| p[i] }.max }]
      end
    end
  end
end

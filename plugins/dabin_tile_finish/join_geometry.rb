# encoding: UTF-8
# Pure Ruby orthogonal solid union and external edge chamfer.
module Dabin
  module TileFinish
    module JoinGeometry
      extend self
      G=Geometry
      EPS=1e-6
      def box(x0,x1,y0,y1,z0,z1); [[x0,y0,z0],[x1,y1,z1]]; end
      def jendai(d)
        l,h,dep,b,leg,side=d
        [box(0,l,0,dep,h-b,h), side=='왼쪽' ? box(0,leg,0,dep,0,h-b) : box(l-leg,l,0,dep,0,h-b)]
      end
      def partition(t,w,h); [box(0,t,0,w,0,h)]; end
      def connected?(a,b)
        a.any? { |aa| b.any? { |bb| v=3.times.map { |i| [aa[1][i],bb[1][i]].min-[aa[0][i],bb[0][i]].max }; v.all? { |x| x>=-EPS } && v.count { |x| x>EPS }>=2 } }
      end
      def coord(v); (v/EPS).round*EPS; end
      def boundary(boxes)
        axes=3.times.map { |i| boxes.flat_map { |b| b.map { |p| coord(p[i]) } }.uniq.sort }
        occ={}; axes[0].each_cons(2).with_index do |(x0,x1),i|
          axes[1].each_cons(2).with_index do |(y0,y1),j|
            axes[2].each_cons(2).with_index do |(z0,z1),k|
              p=[(x0+x1)/2,(y0+y1)/2,(z0+z1)/2]
              occ[[i,j,k]]=true if boxes.any? { |b| 3.times.all? { |a| p[a]>b[0][a]-EPS && p[a]<b[1][a]+EPS } }
            end
          end
        end
        faces=[]
        occ.each_key do |id|
          3.times do |axis|
            [-1,1].each do |sgn|
              neighbor=id.dup; neighbor[axis]+=sgn; next if occ[neighbor]
              u=(axis+1)%3; v=(axis+2)%3
              poly=[[0,0],[1,0],[1,1],[0,1]].map do |a,b|
                p=Array.new(3); p[axis]=axes[axis][id[axis]+(sgn>0 ? 1 : 0)]; p[u]=axes[u][id[u]+a]; p[v]=axes[v][id[v]+b]; p
              end
              faces << (sgn>0 ? poly : poly.reverse)
            end
          end
        end
        faces
      end
      def convex_edges(faces,boxes)
        e=Hash.new { |h,k| h[k]=[] }
        faces.each do |f|
          n=G.normal(f)
          f.each_index { |i| a=f[i]; b=f[(i+1)%f.size]; e[[a,b].sort] << [a,b,n] }
        end
        e.values.filter_map do |adj|
          next unless adj.size==2
          a,b,n=adj[0]; m=adj[1][2]; next if G.dot(n,m).abs>0.1
          # Skip the floor and the common rear mounting plane; bevel exposed edges only.
          next if [n,m].any? { |q| q[2]<-0.9 && [a[2],b[2]].max<=boxes.map { |r| r[0][2] }.min+EPS }
          next if [n,m].any? { |q| q[1]<-0.9 && [a[1],b[1]].max<=boxes.map { |r| r[0][1] }.min+EPS }
          next unless G.dot(G.cross(G.sub(b,a),m),n)<-EPS # outward oriented convex turn
          [a,b,n,m]
        end
      end
      # Work on an axis-aligned cell grid rather than repeatedly subtracting
      # wedges from the entire mesh. Every cut is restricted to its exterior
      # edge neighbourhood; adjacent cells share identical coordinate planes.
      def clip_half(poly,n,w)
        out=[]
        poly.each_with_index do |b,i|
          a=poly[i-1]; da=G.dot(n,a)-w; db=G.dot(n,b)-w
          ai=da<=EPS; bi=db<=EPS
          if ai!=bi && (da-db).abs>EPS
            out << G.add(a,G.mul(G.sub(b,a),da/(da-db)))
          end
          out << b if bi
        end
        G.clean(out)
      end
      def clip_solid(fs,n,w)
        points=fs.flatten(1); ds=points.map { |p| G.dot(n,p)-w }
        return fs if ds.max<=EPS
        return [] if ds.min>=-EPS
        result=fs.filter_map { |f| q=clip_half(f,n,w); q if G.normal(q) }
        on=result.flatten(1).select { |p| (G.dot(n,p)-w).abs<4*EPS }.uniq { |p| p.map { |x| coord(x) } }
        if on.size>=3
          center=G.mul(on.reduce([0.0,0.0,0.0]) { |r,p| G.add(r,p) },1.0/on.size)
          nn=G.unit(n); u=G.unit(G.cross(nn,nn[0].abs<0.8 ? [1,0,0] : [0,1,0])); v=G.cross(nn,u)
          q=on.sort_by { |p| d=G.sub(p,center); Math.atan2(G.dot(d,v),G.dot(d,u)) }
          result << q if G.normal(q)
        end
        result
      end
      # Difference of two convex coplanar polygons. Keep the parts outside
      # each successive boundary half-plane of the neighbouring cell.
      def simplify(poly)
        p=G.clean(poly.map { |v| v.map { |x| coord(x) } })
        loop do
          break if p.size<3
          i=p.each_index.find do |j|
            a=p[j-1]; b=p[j]; c=p[(j+1)%p.size]; d=G.sub(c,a); l=G.norm(d)
            l<EPS || G.norm(G.cross(G.sub(b,a),d))/l<3*EPS
          end
          break unless i
          p.delete_at(i)
        end
        p
      end
      def planar_difference(poly,other)
        return [poly] unless other
        return [] if poly.sort==other.sort
        n=G.normal(other); rest=poly; result=[]
        other.each_index do |i|
          a=other[i]; b=other[(i+1)%other.size]; side=G.unit(G.cross(G.sub(b,a),n)); next unless side
          w=G.dot(side,a)
          outside=clip_half(rest,G.mul(side,-1),-w)
          result << outside if G.normal(outside)
          rest=clip_half(rest,side,w)
          break unless G.normal(rest)
        end
        result
      end
      def cell_faces(lo,hi)
        3.times.flat_map do |axis|
          [-1,1].map do |sgn|
            u=(axis+1)%3; v=(axis+2)%3
            p=[[0,0],[1,0],[1,1],[0,1]].map do |a,b|
              q=Array.new(3); q[axis]=(sgn>0 ? hi : lo)[axis]; q[u]=(a==1 ? hi : lo)[u]; q[v]=(b==1 ? hi : lo)[v]; q
            end
            sgn>0 ? p : p.reverse
          end
        end
      end
      # At a re-entrant corner two exposed bevels must meet on their
      # diagonal intersection, not stop independently at the old vertex.
      def inside?(p,boxes)
        boxes.any? { |b| 3.times.all? { |i| p[i]>b[0][i]+EPS && p[i]<b[1][i]-EPS } }
      end
      def corner_cuts(edges,boxes,cut)
        at=Hash.new { |h,k| h[k]=[] }
        edges.each { |a,b,n,m| at[a] << [n,m]; at[b] << [n,m] }
        result=[]
        at.each do |p,pairs|
          pairs.combination(2) do |a,b|
            common=(a & b); next unless common.size==1
            n=common.first; m=(a-[n]).first; k=(b-[n]).first
            next unless G.dot(m,k).abs<0.1
            # Probe all four quadrants just inside the shared face.
            step=[cut*0.1,0.001].min
            origin=G.sub(p,G.mul(n,step))
            states=[[-1,-1],[-1,1],[1,-1],[1,1]].map do |i,j|
              inside?(G.add(origin,G.add(G.mul(m,i*step),G.mul(k,j*step))),boxes)
            end
            next unless states==[true,true,true,false]
            lo,hi=G.bounds([[p,G.sub(p,G.mul(G.add(G.add(n,m),k),cut))]])
            planes=[G.add(n,m),G.add(n,k)].map { |v| [v,G.dot(v,p)-cut] }
            result << [lo,hi,planes]
          end
        end
        result.uniq
      end
      # Remove the intersection of the outside half-spaces. The retained
      # pieces are convex and disjoint, and meet along a diagonal miter.
      def subtract_corner(fs,planes)
        rest=fs; out=[]
        planes.each do |n,w|
          part=clip_solid(rest,n,w); out << part unless part.empty?
          rest=clip_solid(rest,G.mul(n,-1),-w); break if rest.empty?
        end
        out
      end
      def external_faces(parts)
        bins=Hash.new { |h,k| h[k]=[[],[]] }
        parts.each do |fs|
          fs.each do |poly|
            p=simplify(poly); n=G.normal(p); next unless n
            i=(0..2).find { |j| n[j].abs>EPS }; sign=n[i]>0 ? 0 : 1
            nn=sign==0 ? n : G.mul(n,-1)
            key=(nn+[G.dot(nn,p[0])]).map { |v| (v/(EPS*8)).round }
            bins[key][sign] << [p,*G.bounds([p])]
          end
        end
        result=[]
        bins.each_value do |sides|
          sides.each_with_index do |own,sgn|
            own.each do |p,lo,hi|
              remaining=[p]
              sides[1-sgn].each do |other,ol,oh|
                next unless 3.times.all? { |i| hi[i]>=ol[i]-EPS && oh[i]>=lo[i]-EPS }
                remaining=remaining.flat_map { |f| planar_difference(f,other) }
                break if remaining.empty?
              end
              result.concat(remaining)
            end
          end
        end
        result.filter_map { |f| p=simplify(f); p if G.normal(p) }
      end
      def faces(boxes,cut=0.0)
        # Snap original bounds once, so identical junctions share coordinates.
        boxes=boxes.map { |b| b.map { |p| p.map { |v| coord(v) } } }
        raw=boundary(boxes); return raw if cut<=0
        edges=convex_edges(raw,boxes)
        cuts=edges.map do |a,b,n,m|
          pts=[a,b,G.sub(a,G.mul(n,cut)),G.sub(b,G.mul(n,cut)),G.sub(a,G.mul(m,cut)),G.sub(b,G.mul(m,cut))]
          lo,hi=G.bounds([pts]); nn=G.add(n,m)
          [lo,hi,nn,G.dot(nn,a)-cut]
        end
        corners=corner_cuts(edges,boxes,cut)
        axes=3.times.map do |i|
          (boxes.flat_map { |b| b.map { |p| p[i] } }+(cuts+corners).flat_map { |lo,hi,*_| [lo[i],hi[i]] }).map { |v| coord(v) }.uniq.sort
        end
        parts=[]
        axes[0].each_cons(2) do |x0,x1|
          axes[1].each_cons(2) do |y0,y1|
            axes[2].each_cons(2) do |z0,z1|
              lo=[x0,y0,z0]; hi=[x1,y1,z1]; mid=G.mul(G.add(lo,hi),0.5)
              next unless boxes.any? { |b| 3.times.all? { |a| mid[a]>b[0][a]-EPS && mid[a]<b[1][a]+EPS } }
              f=cell_faces(lo,hi)
              cuts.each do |cl,ch,n,w|
                next unless 3.times.all? { |a| mid[a]>cl[a]-EPS && mid[a]<ch[a]+EPS }
                f=clip_solid(f,n,w); break if f.empty?
              end
              next if f.empty?
              pieces=[f]
              corners.each do |cl,ch,planes|
                next unless 3.times.all? { |a| mid[a]>cl[a]-EPS && mid[a]<ch[a]+EPS }
                pieces=pieces.flat_map { |piece| subtract_corner(piece,planes) }
              end
              parts.concat(pieces)
            end
          end
        end
        external_faces(parts)
      end
      def volume(faces)
        faces.sum { |f| (1...f.size-1).sum { |i| G.dot(f[0],G.cross(f[i],f[i+1]))/6.0 } }
      end
    end
  end
end

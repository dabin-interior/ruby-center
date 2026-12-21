# encoding: UTF-8
module Dabin
  module TileFinish
    module PartitionGeometry
      extend self
      # x: thickness along wall, y: projection into room, z: height.
      def box(t,w,h)
        raise ArgumentError,'파티션 치수 오류' unless [t,w,h].all? { |v| v.finite? && v>0 }
        a=[0.0,0.0,0.0]; b=[t,0.0,0.0]; c=[t,w,0.0]; d=[0.0,w,0.0]
        e,f,g,i=[a,b,c,d].map { |x,y,_| [x,y,h] }
        [[d,c,b,a],[e,f,g,i],[a,b,f,e],[b,c,g,f],[c,d,i,g],[d,a,e,i]]
      end
      # Offset is clear distance from the chosen wall end to nearest partition face.
      def position(lo,hi,offset,t,side,cursor=nil)
        return nil unless [lo,hi,offset,t].all?(&:finite?) && offset>=0 && t>0 && hi-lo>=t
        x=if cursor
          side=='왼쪽' ? cursor : cursor-t
        else
          side=='왼쪽' ? lo+offset : hi-offset-t
        end
        return nil if x<lo-1e-7 || x+t>hi+1e-7
        [[x,lo].max,hi-t].min
      end
      def height(mode,jen,tile,available)
        return nil unless available.finite? && available>0
        h=mode=='젠다이 높이' ? jen : (tile>0 ? tile : available)
        return nil unless h.finite? && h>0
        [h,available].min
      end
    end
  end
end

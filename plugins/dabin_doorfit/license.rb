# encoding: UTF-8
# 묶음 판매용: 낱개 라이선스는 쓰지 않는다 (사용 등록은 설치센터에서 확인한다)
module DabinDoorFit
  module License
    def self.ok?; true; end
    def self.require_license; true; end
    def self.valid?(_key); true; end
    def self.stored; ''; end
    def self.save(_key); nil; end
    def self.machine_code; ''; end
    def self.show_dialog; nil; end
  end
end

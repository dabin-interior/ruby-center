# encoding: UTF-8
# 설치센터 (DabinCenter): 루비 묶음의 목록을 인터넷에서 읽어, 고른 루비를 설치하거나 새 버전으로 바꾼다.
#   목록(manifest.json)과 파일은 GitHub 저장소에 있고, 판매자가 '배포'를 누르면 바뀐다.
#   어떤 파일이 바뀌었는지는 파일마다의 지문(git blob sha)으로 비교한다 → 바뀐 파일만 받는다.
require 'sketchup.rb'
require 'json'
require 'digest'
require 'fileutils'
require 'erb'

module DabinCenter
  REPO = 'dabin-interior/ruby-center' unless defined?(REPO)
  RAW = "https://raw.githubusercontent.com/#{REPO}/main/" unless defined?(RAW)
  PLUG = File.dirname(File.dirname(__FILE__)) unless defined?(PLUG)      # Plugins 폴더
  DICT = 'DabinCenter' unless defined?(DICT)

  YT_CHANNEL = 'https://youtube.com/channel/UCsuIlFyJBJRDKfOWpIIpuKg'.freeze unless defined?(YT_CHANNEL)      # 설치센터 위쪽 '스케치팩토리 유튜브' 줄이 여는 주소
  YOUTUBE = 'https://www.youtube.com/@%EC%8A%A4%EC%BC%80%EC%B9%98%ED%8C%A9%ED%86%A0%EB%A6%AC'.freeze unless defined?(YOUTUBE)      # 유튜브 채널 @스케치팩토리 (알림 창의 '채널 열기')

  def self.log(msg)
    dir = File.join(File.dirname(__FILE__), '_info')
    Dir.mkdir(dir) unless File.directory?(dir)
    File.open(File.join(dir, 'log.txt'), 'a:UTF-8') { |f| f.puts("#{Time.now} #{msg}") }
  rescue StandardError
    nil
  end

  # 만드는 사람의 컴퓨터인가 (배포 루비가 있으면). 거기서는 설치·업데이트를 막는다 - 작업 중인 파일이 덮어써지지 않게
  def self.dev?
    File.exist?(File.join(PLUG, 'dabin_publish.rb'))
  end

  def self.enc(rel)
    rel.split('/').map { |s| ERB::Util.url_encode(s) }.join('/')
  end

  # 파일 지문 (git 이 쓰는 것과 같은 계산)
  def self.blob_sha(bytes)
    Digest::SHA1.hexdigest("blob #{bytes.bytesize}\0".b + bytes.b)
  end

  def self.local_sha(rel, id = nil)
    p = File.join(PLUG, rel)
    return nil unless File.file?(p)
    # 만드는 컴퓨터: 배포할 때 로더 파일 등은 내용을 바꿔서 올리므로, 올라가는 내용 그대로를 놓고 견준다
    # (그러지 않으면 배포를 마쳐도 모든 루비가 늘 '업데이트'로 보이고 공지가 사라지지 않는다)
    if id && dev? && defined?(::DabinPublish) && ::DabinPublish.respond_to?(:content)
      return blob_sha(::DabinPublish.content(id, rel))
    end
    blob_sha(File.binread(p))
  rescue StandardError
    nil
  end

  # 인터넷에서 받기 (끝나면 blk 에 내용 또는 nil)
  def self.get(url, &blk)
    @reqs ||= []
    req = Sketchup::Http::Request.new(url, Sketchup::Http::GET)
    req.headers = { 'Cache-Control' => 'no-cache' }
    @reqs << req
    req.start do |rq, res|
      @reqs.delete(rq)
      ok = res && res.status_code.to_i == 200
      log("받기 실패 #{res ? res.status_code : '-'}: #{url}") unless ok
      blk.call(ok ? res.body : nil)
    end
  rescue StandardError => e
    log("받기 오류: #{e.class}: #{e.message}")
    blk.call(nil)
  end

  # 루비 하나의 상태: :none = 안 깔림 · :update = 새 버전 있음 · :ok = 최신. 받아야 할 파일 목록도 같이
  def self.state_of(pl)
    need = pl['files'].select { |rel, sha, _| local_sha(rel, pl['id']) != sha }.map(&:first)
    st = if !File.exist?(File.join(PLUG, "#{pl['id']}.rb")) then :none
         elsif need.empty? then :ok
         else :update
         end
    [st, need]
  end

  # 루비의 대표 아이콘 주소: 이 컴퓨터에 있으면 그 파일, 없으면 인터넷에서
  def self.icon_of(id)
    rel = "dabin_center/icons/#{id}.png"
    rel = 'dabin_center/icon.png' if id == 'dabin_center'
    loc = File.join(PLUG, rel)
    File.exist?(loc) ? 'file:///' + loc.tr('\\', '/').split('/').map { |q| q =~ /\A[A-Za-z]:\z/ ? q : ERB::Util.url_encode(q) }.join('/') : RAW + 'plugins/' + enc(rel)
  end

  # 이 루비의 가장 최근 '바뀐 내용' 한 줄 (없으면 빈 글)
  def self.news_of(pl)
    l = pl['log']
    l.is_a?(Array) && l[0].is_a?(Array) ? l[0][1].to_s : ''
  end

  def self.rows
    (@manifest ? @manifest['plugins'] : []).map do |pl|
      st, need = state_of(pl)
      next if pl['id'] == 'dabin_center' && st == :ok          # 설치센터 자신은 새 버전이 있을 때만 목록에 보인다
      next unless dev? || Lic.allowed?(pl['id'])              # 낱개 키면 산 루비만 보인다
      { id: pl['id'], name: pl['id'] == 'dabin_center' ? '설치센터 (이 프로그램의 새 버전)' : pl['name'], icon: icon_of(pl['id']), state: st.to_s, need: need.size, size: (pl['files'].sum { |f| f[2].to_i } / 1024.0 / 1024.0).round(1), busy: (@busy || {})[pl['id']] ? true : false, log: news_of(pl) }
    end.compact
  end

  def self.push
    return unless @dlg && @dlg.visible?
    @dlg.execute_script("setRows(#{rows.to_json}, #{(@note || '').to_json}, #{dev? ? 'true' : 'false'})")
  rescue StandardError => e
    log("창 그리기 오류: #{e.message}")
  end

  def self.refresh
    @note = '목록을 읽는 중…'
    push
    get(RAW + "manifest.json?t=#{Time.now.to_i}") do |body|
      begin
        @manifest = body ? JSON.parse(body.force_encoding('UTF-8')) : nil
      rescue StandardError
        @manifest = nil
      end
      @note = @manifest ? "목록 #{(@manifest['published'] || '').to_s} 기준" : '목록을 읽지 못했습니다. 인터넷 연결을 확인하고 새로고침을 눌러 주세요.'
      push
      tell_updates
    end
  end

  # 새 버전이 있으면 설치센터 창 안에 공지를 넣지 않고, 따로 알림 창을 띄워 루비마다 무엇이 바뀌었는지 보여 준다
  # (같은 배포에 대해서는 스케치업을 한 번 켜 둔 동안 한 번만)
  def self.tell_updates
    return if dev? || @running || @manifest.nil? || (@pop && @pop.visible?)
    upl = @manifest['plugins'].select { |pl| Lic.allowed?(pl['id']) && state_of(pl)[0] == :update }
    return if upl.empty?
    sig = @manifest['published'].to_s
    return if @shown_sig == sig
    @shown_sig = sig
    pop('루비 새 버전이 있습니다 — 바뀐 내용', upl.map { |pl| [shown(pl), news_of(pl), pl['id']] }, '지금 업데이트할까요?', :ask, upl.map { |pl| pl['id'] }, '업데이트')
  rescue StandardError => e
    log("새 버전 알림 오류: #{e.class}: #{e.message}")
  end

  # 루비 하나 설치·업데이트: 바뀐 파일만 차례로 받는다
  def self.install(id, &done)
    pl = (@manifest ? @manifest['plugins'] : []).find { |q| q['id'] == id }
    return unless pl
    return UI.messagebox('이 컴퓨터는 루비를 만드는 컴퓨터라서 설치·업데이트를 하지 않습니다 (작업 중인 파일이 덮어써지지 않게).') if dev?
    unless Lic.allowed?(id)
      done.call(false) if done
      return
    end
    @busy ||= {}
    if @busy[id]
      done.call(false) if done
      return
    end
    st, need = state_of(pl)
    fresh = st == :none
    @busy[id] = true
    queue = need.dup
    total = queue.size
    failed = []
    step = lambda do
      if queue.empty?
        @busy.delete(id)
        if failed.empty?
          begin
            load File.join(PLUG, "#{id}.rb") if fresh           # 새로 깐 것은 바로 쓸 수 있게 불러온다
          rescue Exception => e
            log("불러오기 오류 #{id}: #{e.class}: #{e.message}")
          end
          @note = fresh ? "#{pl['name']} 설치했습니다." : "#{pl['name']} 업데이트했습니다#{news_of(pl).empty? ? '' : " (#{news_of(pl)})"}. 스케치업을 다시 켜면 새 버전이 적용됩니다."
        else
          @note = "#{pl['name']}: 파일 #{failed.size}개를 받지 못했습니다. 다시 눌러 주세요."
        end
        push
        done.call(failed.empty?) if done
        next
      end
      rel = queue.shift
      @note = "#{pl['name']} 받는 중… #{total - queue.size}/#{total}"
      push
      get(RAW + 'plugins/' + enc(rel)) do |body|
        if body
          begin
            dst = File.join(PLUG, rel)
            FileUtils.mkdir_p(File.dirname(dst))
            File.binwrite(dst, body)
          rescue StandardError => e
            log("쓰기 오류 #{rel}: #{e.message}")
            failed << rel
          end
        else
          failed << rel
        end
        step.call
      end
    end
    step.call
  end

  def self.install_all
    run_list(rows.select { |r| r[:state] != 'ok' }.map { |r| r[:id] })
  end

  def self.shown(pl)
    pl['id'] == 'dabin_center' ? '설치센터' : pl['name'].to_s
  end

  # 여러 루비를 차례로 설치·업데이트하고, 끝나면 무엇이 바뀌었는지 창으로 알려 준다
  def self.run_list(ids)
    return if dev? && UI.messagebox('이 컴퓨터는 루비를 만드는 컴퓨터라서 설치·업데이트를 하지 않습니다 (작업 중인 파일이 덮어써지지 않게).')
    pls = ids.map { |id| (@manifest ? @manifest['plugins'] : []).find { |q| q['id'] == id } }.compact
    pls = pls.select { |pl| Lic.allowed?(pl['id']) && state_of(pl)[0] != :ok }
    return if pls.empty? || @running
    @running = true
    total = pls.size
    ok = []; bad = []
    nxt = lambda do
      pl = pls.shift
      if pl.nil?
        @running = false
        items = ok.map { |q, fresh| [shown(q), fresh ? '새로 설치했습니다' : (news_of(q).empty? ? '새 버전으로 바꿨습니다' : news_of(q)), q['id']] }
        items += bad.map { |q| [shown(q), '받지 못했습니다. 설치센터에서 다시 눌러 주세요', q['id']] }
        fresh_only = bad.empty? && ok.all? { |_q, fresh| fresh }
        pop(bad.empty? ? (fresh_only ? '설치했습니다' : '업데이트했습니다') : '일부를 받지 못했습니다', items,
            ok.any? { |_q, fresh| !fresh } ? '스케치업을 다시 켜면 새 버전이 적용됩니다.' : '', :done)
        next
      end
      fresh = state_of(pl)[0] == :none
      pop_status("#{shown(pl)} 받는 중… (#{total - pls.size}/#{total})")
      install(pl['id']) do |good|
        good ? (ok << [pl, fresh]) : (bad << pl)
        nxt.call
      end
    end
    nxt.call
  end

  # 알림 창. mode = :ask (업데이트할지 묻기: 업데이트 / 나중에) · :done (결과: 확인)
  def self.pop(title, items, foot, mode, ids = [], go = '업데이트')
    @pop.close if @pop && @pop.visible?
    e = lambda { |t| ERB::Util.html_escape(t.to_s) }
    # 루비마다 아이콘 · 이름 · 바뀐 내용을 한 줄씩 (바뀐 내용은 ' · ' · ' / ' · ';' 로 나눠 줄마다 점을 찍는다)
    rows_n = 0
    list = items.map do |n, t, id|
      bits = t.to_s.split(%r{\s+·\s+|\s+/\s+|;\s*|\n}).map(&:strip).reject(&:empty?)
      rows_n += [bits.size, 1].max
      ic = id ? %(<img src="#{e.call(icon_of(id))}" onerror="this.style.visibility='hidden'">) : ''
      body = bits.size > 1 ? %(<ul>#{bits.map { |b| "<li>#{e.call(b)}</li>" }.join}</ul>) : (bits.empty? ? '' : %(<div class="t">#{e.call(bits[0])}</div>))
      %(<div class="it">#{ic}<div class="tx"><b>#{e.call(n)}</b>#{body}</div></div>)
    end.join
    btn = if mode == :ask
            %(<button onclick="sketchup.later()">나중에</button><button class="pri" id="go" onclick="this.disabled=true;sketchup.go()">#{e.call(go)}</button>)
          else
            '<button class="pri" onclick="sketchup.later()">확인</button>'
          end
    html = <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;font-size:13px;color:#1f2733;background:#eef1f5;user-select:none}
.head{padding:12px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold}
.list{position:absolute;top:46px;bottom:92px;left:0;right:0;overflow-y:auto;padding:10px 12px}
.yt{position:absolute;bottom:56px;left:0;right:0;height:36px;padding:0 14px;background:#fff7f6;border-top:1px solid #f1d2cf;display:flex;align-items:center;gap:8px;font-size:12.5px;color:#3d4756;cursor:pointer}.yt b{color:#d93025;white-space:nowrap}.yt u{margin-left:auto;color:#1f64d6;white-space:nowrap}
.it{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:10px 12px;margin-bottom:8px;display:flex;gap:12px;align-items:flex-start}
.it img{width:40px;height:40px;flex:none}.it .tx{flex:1;min-width:0}.it b{font-size:14px}
.it .t{color:#3d4756;font-size:13px;margin-top:4px;line-height:1.55}
.it ul{margin:5px 0 0;padding-left:18px;color:#3d4756;font-size:13px;line-height:1.6}.it li{margin:1px 0}
.foot{position:absolute;bottom:0;left:0;right:0;height:56px;padding:10px 12px;background:#fff;border-top:1px solid #dde2ea;display:flex;align-items:center;gap:8px}
.note{flex:1;font-size:12px;color:#5b6676}
button{font:inherit;padding:7px 16px;border:1px solid #c8cfda;background:#fff;border-radius:6px;cursor:pointer}
button.pri{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}button:disabled{opacity:.45;cursor:default}
</style></head><body>
<div class="head">#{e.call(title)}</div><div class="list">#{list}</div>
<div class="yt" onclick="sketchup.yt()"><b>▶ 유튜브</b>「스케치팩토리」에서 업데이트 · 사용법을 확인하세요<u>채널 열기</u></div>
<div class="foot"><div class="note" id="note">#{e.call(foot)}</div>#{btn}</div>
<script>function setNote(t){document.getElementById('note').textContent=t;}</script></body></html>
    HTML
    h = [[206 + items.size * 52 + rows_n * 22, 286].max, 676].min
    @pop = UI::HtmlDialog.new(dialog_title: '설치센터', preferences_key: 'DabinCenterPop', width: 480, height: h, resizable: true, style: UI::HtmlDialog::STYLE_DIALOG)
    @pop.add_action_callback('later') { |_c| @pop.close }
    @pop.add_action_callback('yt') { |_c| UI.openURL(YOUTUBE) }
    @pop.add_action_callback('go') { |_c| DabinCenter.run_list(ids) }
    @pop.set_size(480, h)
    @pop.set_html(html)
    @pop.center
    @pop.show
  rescue StandardError => err
    log("알림 창 오류: #{err.class}: #{err.message}")
  end

  def self.pop_status(text)
    @pop.execute_script("setNote(#{text.to_json})") if @pop && @pop.visible?
    @note = text
    push
  rescue StandardError
    nil
  end

  # 스케치업을 켤 때 조용히 새 버전이 있는지 보고, 있으면 화면 구석에 알림을 띄운다 (설치해 둔 루비만 센다)
  def self.check_updates
    return if dev? || !Lic.ok?
    get(RAW + "manifest.json?t=#{Time.now.to_i}") do |body|
      begin
        man = body ? JSON.parse(body.force_encoding('UTF-8')) : nil
        next unless man
        @manifest = man
        upl = man['plugins'].select { |pl| Lic.allowed?(pl['id']) && state_of(pl)[0] == :update }
        # 새로 나온 루비: 지난번까지 목록에 없던 것 (처음 한 번은 지금 목록을 '이미 본 것'으로 적어만 둔다)
        ids = man['plugins'].map { |pl| pl['id'].to_s }
        known = Sketchup.read_default(DICT, 'known', '').to_s.split(',')
        fresh = known.empty? ? [] : man['plugins'].select { |pl| !known.include?(pl['id'].to_s) && Lic.allowed?(pl['id']) && state_of(pl)[0] == :none }
        Sketchup.write_default(DICT, 'known', (known | ids).join(','))
        next if upl.empty? && fresh.empty?
        if fresh.empty?
          sig = man['published'].to_s
          next if Sketchup.read_default(DICT, 'told', '').to_s == sig && @told       # 같은 배포에 대해 한 번 켤 때 한 번만
          @told = true
          Sketchup.write_default(DICT, 'told', sig)
        end
        # 새 루비가 나왔거나 새 버전이 있으면 무엇인지 보여 주고, 설치·업데이트할지 묻는다
        items = fresh.map { |pl| ["새 루비 · #{shown(pl)}", pl['desc'].to_s, pl['id']] } + upl.map { |pl| [shown(pl), news_of(pl), pl['id']] }
        title = fresh.empty? ? '루비 새 버전이 있습니다' : (upl.empty? ? '새 루비가 나왔습니다' : '새 루비가 나왔고, 새 버전도 있습니다')
        @shown_sig = man['published'].to_s                     # 방금 알렸으니 설치센터를 열 때 같은 알림을 또 띄우지 않는다
        pop(title, items, fresh.empty? ? '지금 업데이트할까요?' : (upl.empty? ? '지금 설치할까요?' : '지금 설치·업데이트할까요?'), :ask,
            (fresh + upl).map { |pl| pl['id'] }, fresh.empty? ? '업데이트' : (upl.empty? ? '설치' : '설치·업데이트'))
      rescue StandardError => e
        log("업데이트 확인 오류: #{e.class}: #{e.message}")
      end
    end
  end

  def self.html
    <<-HTML
<!DOCTYPE html><html><head><meta charset="UTF-8"><style>
*{box-sizing:border-box}body{margin:0;font-family:'Malgun Gothic','Segoe UI',sans-serif;font-size:13px;color:#1f2733;background:#eef1f5;user-select:none}
.head{padding:12px 14px;background:#fff;border-bottom:1px solid #dde2ea;font-size:15px;font-weight:bold;display:flex;align-items:center;gap:8px}
.head span{font-size:12px;font-weight:normal;color:#7a8494;flex:1}
button{font:inherit;padding:6px 12px;border:1px solid #c8cfda;background:#fff;border-radius:6px;cursor:pointer}
button.pri{background:#1f64d6;border-color:#1f64d6;color:#fff;font-weight:bold}button:disabled{opacity:.45;cursor:default}
.yt{position:absolute;top:50px;left:0;right:0;height:38px;display:flex;align-items:center;gap:8px;padding:0 14px;background:#fff5f5;border-bottom:1px solid #f1c9c9;color:#b3261e;font-weight:bold;font-size:12.5px;cursor:pointer;white-space:nowrap;overflow:hidden}
.yt:hover{background:#ffe9e9}.yt i{font-style:normal;background:#e53935;color:#fff;border-radius:5px;padding:1px 7px;font-size:11px}.yt u{margin-left:auto;text-decoration:none;font-weight:normal;color:#8a5a5a}
.list{padding:12px;overflow-y:auto;position:absolute;top:88px;bottom:52px;left:0;right:0;display:grid;grid-template-columns:repeat(auto-fill,minmax(104px,1fr));gap:10px;align-content:start}
.card{background:#fff;border:1px solid #dde2ea;border-radius:10px;padding:10px 6px 8px;text-align:center;position:relative}
.card.can{cursor:pointer}.card.can:hover{border-color:#1f64d6;box-shadow:0 2px 8px rgba(31,100,214,.18)}
.card img{width:64px;height:64px;display:block;margin:0 auto 6px}.card.none img{opacity:.55}
.nm{font-weight:bold;font-size:12.5px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.st{font-size:11px;margin-top:3px;white-space:nowrap}.ok{color:#188038}.up{color:#c2185b;font-weight:bold}.no{color:#1f64d6;font-weight:bold}.bz{color:#6b7686}
.news{grid-column:1/-1;background:#fff7fa;border:1px solid #f3c6d6;border-radius:10px;padding:9px 12px;font-size:12px;line-height:1.6;user-select:text}.news b{color:#c2185b}
.empty{grid-column:1/-1;color:#6b7686;padding:20px;text-align:center}
.foot{position:absolute;bottom:0;left:0;right:0;height:52px;background:#fff;border-top:1px solid #dde2ea;display:flex;align-items:center;gap:8px;padding:0 12px}
.note{flex:1;color:#4a5564;font-size:12px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
</style></head><body>
<div class="head">설치센터<span id="sub"></span><button onclick="sketchup.rekey()" title="루비를 더 샀을 때 받은 키를 여기서 추가합니다 (전에 넣은 키는 그대로 유지됩니다)">키 추가</button></div>
<div class="yt" onclick="sketchup.yt()" title="유튜브 채널을 엽니다"><i>▶</i>스케치팩토리 유튜브 — 사용법 및 업데이트 내용 보기<u>열기 ›</u></div>
<div class="list" id="list"></div>
<div class="foot"><div class="note" id="note"></div><button onclick="sketchup.refresh()">새로고침</button><button class="pri" id="all" onclick="sketchup.all()">모두 설치·업데이트</button></div>
<script>
function esc(s){return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/"/g,'&quot;');}
function setRows(rows,note,dev){var h='',todo=0;
  rows.forEach(function(r){var can=r.state!='ok'&&!r.busy&&!dev;if(r.state!='ok')todo++;
    var st=r.busy?'<span class="bz">받는 중…</span>':(r.state=='ok'?'<span class="ok">✔ 최신</span>':(r.state=='update'?'<span class="up">● 업데이트</span>':'<span class="no">＋ 설치</span>'));
    h+='<div class="card '+(can?'can ':'')+(r.state=='none'?'none':'')+'" title="'+esc(r.name+(r.log?' — '+r.log:''))+'"'+(can?' onclick="sketchup.install(\\''+esc(r.id)+'\\')"':'')+'><img src="'+esc(r.icon)+'" onerror="this.style.visibility=\\'hidden\\'"><div class="nm">'+esc(r.name)+'</div><div class="st">'+st+'</div></div>';});
  if(!rows.length)h='<div class="empty">목록이 비어 있습니다.</div>';
  document.getElementById('list').innerHTML=h;document.getElementById('note').textContent=(dev?'만드는 컴퓨터라서 설치·업데이트는 하지 않습니다. ':'')+(note||'');
  document.getElementById('sub').textContent=rows.length?('루비 '+rows.length+'개'+(todo?' · 설치·업데이트할 것 '+todo+'개':' · 모두 최신')):'';
  document.getElementById('all').disabled=!todo||dev;}
</script></body></html>
    HTML
  end

  def self.show
    unless Lic.ok? || dev?            # 만드는 사람 컴퓨터에서는 등록 없이 목록만 본다
      Lic.show_dialog { DabinCenter.show }
      return
    end
    if @dlg && @dlg.visible?
      @dlg.bring_to_front
    else
      @dlg = UI::HtmlDialog.new(dialog_title: '설치센터', preferences_key: 'DabinCenterMain', width: 520, height: 640, resizable: true, style: UI::HtmlDialog::STYLE_DIALOG)
      @dlg.add_action_callback('refresh') { |_c| DabinCenter.refresh }
      @dlg.add_action_callback('yt') { |_c| UI.openURL(YT_CHANNEL) }
      @dlg.add_action_callback('install') { |_c, id| DabinCenter.run_list([id.to_s]) }
      @dlg.add_action_callback('all') { |_c| DabinCenter.install_all }
      @dlg.add_action_callback('rekey') { |_c| Lic.show_dialog(true) { DabinCenter.refresh } }
      @dlg.set_html(html)
      @dlg.show
    end
    UI.start_timer(0.3, false) { DabinCenter.refresh }
  end

  unless file_loaded?(__FILE__)
    file_loaded(__FILE__)
    cmd = UI::Command.new('설치센터') { DabinCenter.show }
    icon = File.join(File.dirname(__FILE__), 'icon.png')
    if File.exist?(icon)
      cmd.small_icon = icon
      cmd.large_icon = icon
    end
    cmd.tooltip = '설치센터'
    cmd.status_bar_text = '루비를 설치하거나 새 버전으로 업데이트합니다.'
    UI.menu('Extensions').add_item(cmd)
    tb = UI::Toolbar.new('설치센터')
    tb.add_item(cmd)
    tb.restore
    UI.start_timer(10, false) { DabinCenter.check_updates }      # 스케치업이 다 켜진 뒤에 한 번
  end
end

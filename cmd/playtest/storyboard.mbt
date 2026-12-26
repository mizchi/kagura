///|
/// A storyboard as `kagura play` keeps it: what the script reported, with the
/// picture of each panel in `src`.
#derive(FromJson)
priv struct Board {
  stand_ins : Array[String]
  panels : Array[Panel]
}

///|
#derive(FromJson)
priv struct Panel {
  scene : String
  shot : Int32
  by : String
  text : String
  /// Missing in a storyboard from before lines had any.
  stand_ins : Array[String]?
  ticks : Int32
  src : String
}

///|
/// One row of the page: a panel, and the one of the earlier storyboard that shows
/// the same line or shot. One of the two may be missing.
priv struct Row {
  before : Panel?
  now : Panel?
}

///|
/// The place of every panel in the scene: the shot, and which one of it. A page
/// that was written anew keeps its place.
fn places(panels : Array[Panel]) -> Array[(String, Int32, Int32)] {
  panels.mapi((i, panel) => {
    let same = panels[:i]
      .iter()
      .filter(other => other.scene == panel.scene && other.shot == panel.shot)
    (panel.scene, panel.shot, same.count())
  })
}

///|
/// Put two storyboards side by side, in the order in which both play.
fn pair_up(before : Array[Panel], now : Array[Panel]) -> Array[Row] {
  let (old, new) = (places(before), places(now))
  let rows : Array[Row] = []
  let mut next = 0
  for i, panel in now {
    let found = old.search(new[i])
    if found is Some(at) {
      // What is missing now is shown where it was.
      while next < at {
        if !new.contains(old[next]) {
          rows.push({ before: Some(before[next]), now: None, })
        }
        next += 1
      }
      next = next.max(at + 1)
    }
    rows.push({ before: found.map(at => before[at]), now: Some(panel), })
  }
  for at in next..<before.length() {
    if !new.contains(old[at]) {
      rows.push({ before: Some(before[at]), now: None, })
    }
  }
  rows
}

///|
fn escape(text : String) -> String {
  text
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
}

///|
fn seconds(ticks : Int32) -> String {
  let tenths = (ticks.to_double() / 6.0).round().to_int()
  "\{tenths / 10}.\{tenths % 10}秒"
}

///|
fn Panel::said(self : Panel) -> String {
  if self.text == "" {
    return "<p class=\"none\">台詞なし</p>"
  }
  let by = if self.by == "" { "" } else { "<b>\{escape(self.by)}</b>" }
  "<p>\{by}\{escape(self.text)}</p>"
}

///|
fn tag(text : String) -> String {
  "<span class=\"tag\">\{escape(text)}</span>"
}

///|
/// A name in `stand_ins` for a reader of the page.
fn reading(name : String) -> String {
  for word in [("voice ", "声"), ("sound ", "音")] {
    if name.strip_prefix(word.0) is Some(rest) {
      return "\{word.1} \{rest}"
    }
  }
  name
}

///|
fn Panel::is_draft(self : Panel) -> Bool {
  self.stand_ins.unwrap_or([]).contains("line")
}

///|
/// What in the line of a panel is still to be finished.
fn Panel::unfinished(self : Panel) -> String {
  self.stand_ins
  .unwrap_or([])
  .map(name => {
    tag("仮の" + (if name == "line" { "台詞" } else { reading(name) }))
  })
  .join("")
}

///|
fn figure(panel : Panel?, label : String) -> String {
  let tag = if label == "" { "" } else { "<figcaption>\{label}</figcaption>" }
  match panel {
    Some(panel) =>
      "<figure>\{tag}<img src=\"\{escape(panel.src)}\" alt=\"\{escape(panel.scene)} カット\{panel.shot}\"></figure>"
    None =>
      "<figure>\{tag}<div class=\"gap\">この場面はありません</div></figure>"
  }
}

///|
fn Row::to_html(self : Row, number : Int32, compared : Bool) -> String {
  guard (if self.now is None { self.before } else { self.now }) is Some(panel) else {
    return ""
  }
  let pictures = if compared {
    figure(self.before, "前") + figure(self.now, "今")
  } else {
    figure(self.now, "")
  }
  let notes = match (self.before, self.now) {
    _ if !compared => ""
    (Some(before), Some(now)) => {
      let words = if (before.by, before.text) == (now.by, now.text) {
        ""
      } else {
        "<div class=\"old\">前の台詞: \{before.said()}</div>"
      }
      let same = if before.src == now.src { tag("絵は同じ") } else { "" }
      same + words
    }
    (None, _) => tag("追加")
    (_, None) => tag("今はない")
  }
  let place = "カット\{panel.shot} ・ \{seconds(panel.ticks)}"
  "<li>\{pictures}<div class=\"words\"><h3>\{number} <small>\{place}</small></h3>\{panel.said()}\{panel.unfinished()}\{notes}</div></li>"
}

///|
let page_style : String =
  #|:root{color-scheme:light dark;--ground:#f3f2ee;--card:#fff;--ink:#22211e;--soft:#66635b;--line:#d5d2c8}
  #|@media(prefers-color-scheme:dark){:root{--ground:#1b1c1e;--card:#26282b;--ink:#eceae4;--soft:#aaa79e;--line:#3d4045}}
  #|*{box-sizing:border-box}
  #|body{margin:0 auto;max-width:1500px;padding:24px;background:var(--ground);color:var(--ink);font:16px/1.7 system-ui,"Hiragino Sans","Noto Sans JP",sans-serif}
  #|h1{font-size:24px;margin:0}
  #|h2{font-size:18px;margin:32px 0 12px}
  #|.about{margin-bottom:12px}
  #|h3{font-size:18px;margin:0;font-variant-numeric:tabular-nums}
  #|small,.about,.none,.old,figcaption{color:var(--soft);font-size:14px;font-weight:normal}
  #|p{margin:4px 0 0;overflow-wrap:anywhere}
  #|p b{margin-right:.8em}
  #|ol{list-style:none;margin:0;padding:0;display:grid;gap:20px;grid-template-columns:repeat(auto-fill,minmax(min(100%,360px),1fr))}
  #|ol.two{grid-template-columns:1fr}
  #|li{background:var(--card);border:1px solid var(--line);border-radius:6px;overflow:hidden;break-inside:avoid}
  #|.two li{display:grid;grid-template-columns:1fr 1fr;column-gap:4px}
  #|figure{margin:0;min-width:0}
  #|figcaption{padding:4px 12px}
  #|img,.gap{display:block;width:100%}
  #|.gap{display:grid;place-items:center;height:calc(100% - 32px);min-height:80px;color:var(--soft);background:var(--ground)}
  #|.words{padding:10px 14px 14px;grid-column:1/-1}
  #|.tag{display:inline-block;margin:6px 6px 0 0;padding:0 8px;border:1px solid var(--line);border-radius:4px;font-size:13px}
  #|.old p{display:inline}
  #|@media(max-width:600px){.two li{grid-template-columns:1fr}.gap{height:80px}}
  #|@media print{body{padding:0;max-width:none}ol{grid-template-columns:1fr 1fr}}

///|
fn stand_in_text(names : Array[String]) -> String {
  if names.is_empty() {
    "なし"
  } else {
    names.map(name => tag(reading(name))).join("")
  }
}

///|
/// A page that needs no other file. `before` is "" or an earlier storyboard to
/// show next to it. The answer is "" when one of the two is no storyboard.
#export_name("storyboardPage")
pub fn storyboard_page(board : String, before : String) -> String {
  page_of(board, before) catch {
    _ => ""
  }
}

///|
fn page_of(board : String, before : String) -> String raise {
  let now : Board = @json.from_json(@json.parse(board))
  let old : Board? = if before == "" {
    None
  } else {
    Some(@json.from_json(@json.parse(before)))
  }
  let rows = match old {
    Some(old) => pair_up(old.panels, now.panels)
    None => now.panels.map(panel => { before: None, now: Some(panel), })
  }
  let sections : Map[String, Array[String]] = Map([])
  for i, row in rows {
    let panel = if row.now is None { row.before } else { row.now }
    let scene = panel.map_or("", panel => panel.scene)
    let items = sections.get_or_init(scene, () => [])
    items.push(row.to_html(i + 1, old is Some(_)))
  }
  let left = "まだ仮のもの: \{stand_in_text(now.stand_ins)}"
  let stand_ins = match old {
    None if now.stand_ins.is_empty() => ""
    None => left
    Some(old) => {
      // A line that was only worded anew is as much of a draft as before.
      let reworded = rows.filter_map(row => {
        guard row is { before: Some(before), now: Some(now), } && now.is_draft() else {
          return None
        }
        Some("\{before.scene}: \{before.text}")
      })
      let done = old.stand_ins.filter(name => {
        !now.stand_ins.contains(name) && !reworded.contains(name)
      })
      "\{left}<br>前は仮だったもの: \{stand_in_text(done)}"
    }
  }
  let kind = if old is Some(_) { " class=\"two\"" } else { "" }
  let body = sections
    .to_array()
    .map(section => {
      // The title says it already when there is only one.
      let heading = if sections.length() > 1 {
        "<h2>\{escape(section.0)}</h2>\n"
      } else {
        ""
      }
      "\{heading}<ol\{kind}>\n\{section.1.join("\n")}\n</ol>"
    })
    .join("\n")
  let title = "絵コンテ: " +
    escape(sections.to_array().map(section => section.0).join("、"))
  (
    $|<!doctype html>
    $|<html lang="ja">
    $|<head>
    $|<meta charset="utf-8">
    $|<meta name="viewport" content="width=device-width">
    $|<title>\{title}</title>
    $|<style>
    $|\{page_style}
    $|</style>
    $|</head>
    $|<body>
    $|<h1>\{title}</h1>
    $|<p class="about">\{stand_ins}</p>
    $|<p class="about">秒数は、シーンの始まりからの時間です。台詞は、出そろって声が終わったら、すぐに次へ送っています。</p>
    $|\{body}
    $|</body>
    $|</html>
    $|
  )
}

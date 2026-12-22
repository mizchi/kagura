// The HUD supplies available actions and current slots. Assignment is a game intent.
export function renderHunterSlotEditor(hud,{escape,icon}) {
  const lesson=hud.tutorial;
  if(lesson&&!lesson.can_bind){
    return `<section class="road-choice"><p class="eyebrow">灯守の参道</p><h2>技の習得</h2><p>参道の祭壇で職業技を試すと、技を自由に付け替えられます。</p><button class="begin-button" data-key="27">参道に戻る</button></section>`;
  }
  if(hud.journey==='bind'){
    const choices=hud.slot_options.filter(a=>a.level>0&&!hud.skills.some(s=>s.key===a.key));
    return `<section class="road-choice"><p class="eyebrow">灯守の参道　 /　 06</p><h2>戦い方を選ぶ</h2>
      <p>3つの技を習得しました。まずはひとつ、<kbd>3</kbd> にセットしましょう。あとで何度でも変更できます。</p>
      <div>${choices.map(a=>`<button data-key="202" data-selection="${a.key}">${icon(a.glyph)}<strong>${escape(a.name)}</strong><span>${escape(a.description)}</span><b>3 にセット　→</b></button>`).join('')}</div></section>`;
  }
  const custom=hud.journey&&hud.journey!=='free';
  const options=hud.slot_options.filter(a=>!custom||a.level>0);
  return `<section class="slot-editor" aria-label="スキルスロット設定">
    <div class="slot-heading"><div><h3>スキルスロット</h3><p>使う技と並び順を選択。設定はセーブごとに保存されます。</p></div><span>左クリック ＝ 1　右クリック ＝ 2</span></div>
    <div class="slot-assignments">${hud.skills.map((skill,i)=>`<label><span><kbd>${i+1}</kbd> ${['左クリック','右クリック','キー 3','キー 4'][i]}</span>
      <select data-hunter-slot="${i}" data-focus="slot-${i}" aria-label="スキルスロット ${i+1}">
      ${custom?`<option value="0" ${skill.key===0?'selected':''}>空き枠</option>`:''}
      ${options.map(action=>`<option value="${action.key}" ${action.key===skill.key?'selected':''} ${action.level<=0?'disabled':''}>${escape(action.name)}${action.level<=0?'（未習得）':action.hold?'（長押し）':''}</option>`).join('')}</select>
      ${custom&&skill.key?`<small>${escape(skill.description)}</small>`:''}</label>`).join('')}</div>
    <p class="slot-hint">別の枠の技を選ぶと位置が入れ替わります。${custom?'通常攻撃は枠から外しても J で使えます。':'未習得の技は下のツリーで解放。'}</p>
    ${lesson?'<button class="begin-button" data-key="27">参道に戻る</button>':''}</section>`;
}

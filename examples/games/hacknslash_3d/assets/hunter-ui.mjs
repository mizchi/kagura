import {setShaderRasterState} from '@kagura-web/kagura-gfx.js';
import {applyObjectPatch,createDependencyGate} from '@kagura-web/kagura-ui-sync.js';
import {createSummonStatus} from './hunter-summons.mjs';
import {createLootLabels} from './hunter-loot.mjs';
import {pressHunterSlot,bindHunterMouse,hunterDigitSlot,hunterHeldActionKey} from './hunter-hotbar.mjs';
import {renderHunterSlotEditor} from './hunter-slot-editor.mjs';
import {renderSaveSelect} from './hunter-save-select.mjs';
import {renderStartingBuilds} from './starting-builds.mjs';
import {createGamepadReader,navigateGamepadMenu} from '@kagura-web/kagura-gamepad.js';
import {createHunterGamepad} from './hunter-gamepad.mjs';
import {gamepadGuide,createGamepadGuide} from './hunter-gamepad-ui.mjs';
import {createControlInput, bindVirtualStick} from '@kagura-web/kagura-controls.js';
import {createHunterInput, skillStatus} from './hunter-input.mjs';
import {bindHunterAim} from './hunter-aim.mjs';
import {createInventoryPanel} from './hunter-inventory.mjs';
import {bindHunterArts} from './hunter-arts.mjs';
import {renderWorldMap} from './hunter-world-map.mjs';
import {renderSkillTree} from './hunter-skill-tree.mjs';
import {createTerrainInput,renderTerrainPanel,bindTerrainPanel} from './hunter-terrain.mjs';
import {createCameraInput,renderCameraPanel,bindCameraPanel,bindTouchCamera,syncCameraViewport} from './hunter-camera.mjs';

const paths={
  skull:'M8 24V20C-1 10 7 3 17 3s18 7 9 17v4h-3v7H11v-7ZM10 13h4v4h-4ZM20 13h4v4h-4ZM15 23l2-4 2 4M15 26v5M19 26v5',
  zombie:'M11 12V7q6-8 12 0v5l-4 3H15ZM15 16l-3 9-5 5M19 16l3 9 5 5M12 18 4 13 2 6M22 18l8-5 2-7M14 8h2M20 8h2',
  chest:'M4 15v14h26V15ZM4 15V9l4-5h18l4 5v6M17 15v7M8 15V6M26 15V6',
  waypoint:'M17 2 26 17 17 30 8 17ZM3 28q14 9 28 0M17 9v13',
  spear:'M5 30 24 8M20 8 30 3 25 14ZM10 22l3 3',
  fist:'M10 18V8q0-4 4-2v10-11q2-3 4 0v11-9q3-3 4 0v10-7q4-2 4 2v12l-7 7H10L4 20q-1-4 3-3l5 5',
  bow:'M10 3q25 14 0 28L19 17ZM3 17h27M25 12l5 5-5 5',
  blade:'M6 26 25 5l2 9-15 15M6 22l8 8M5 31l5-5',
  whirl:'M9 8a12 12 0 1 1-4 14M4 8h7V2M11 22 24 9M17 25l-9-9',
  fire:'M18 3c3 9-4 10-1 15 3-1 6-4 6-7 9 10 4 21-6 21C4 32 2 20 10 12c-1 5 1 7 3 8-3-8 6-10 5-17Z',
  frost:'M17 2v30M4 9l26 16M4 25 30 9M12 5l5 5 5-5M12 29l5-5 5 5M4 15l7-1-1-7M24 27l-1-7 7-1',
  dodge:'M5 12h12M3 19h10M7 26h9M20 8l9 10-9 10M16 18h13',
  bag:'M10 10V6h14v4M7 11h20l3 19H4Z M11 20h12',
  book:'M17 8C12 3 5 5 3 6v24c7-3 11-2 14 1 3-3 7-4 14-1V6c-2-1-9-3-14 2Zm0 0v23',
  pause:'M11 6v23M23 6v23',
  heart:'M17 29 5 17C-3 5 10 0 17 10 24 0 37 5 29 17Z',
  blood:'M17 2C16 9 6 17 6 23a11 11 0 0 0 22 0C28 17 18 9 17 2Z',
  lightning:'M20 2 6 20h10l-2 12L29 13H18Z',
  eye:'M2 17Q17-3 32 17 17 37 2 17Zm20 0a5 5 0 1 1-10 0 5 5 0 0 1 10 0',
  shield:'M17 3 4 8v10q1 8 13 13 12-5 13-13V8ZM17 9v15M11 17h12',
};
const icon=name=>`<svg viewBox="0 0 34 34" aria-hidden="true"><path d="${paths[name]}"/></svg>`;
const escape=value=>String(value).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;');
const root=document.querySelector('#hunter-hud');
const controls=createControlInput();
const input=createHunterInput(controls);
globalThis.__ashenControls=input;
let current=null;
const cameraInput=createCameraInput({save:value=>{try{localStorage.setItem('ashen-hunt-camera-v1',value);}catch{}}});
globalThis.__ashenCamera=cameraInput;
const terrainInput=createTerrainInput();
globalThis.__ashenTerrain=terrainInput;
window.addEventListener('pagehide',()=>cameraInput.flush());
document.addEventListener('visibilitychange',()=>{if(document.hidden)cameraInput.flush();});
bindTouchCamera(document.querySelector('#app'),cameraInput,()=>current?.camera?.mode===1&&current.mode==='playing'&&!current.paused&&current.menu==='none'&&!current.arts?.targeting);
bindHunterAim({stage:document.querySelector('#app'),hud:root,input,
  enabled:()=>current?.mode==='playing'&&!current.paused&&current.menu==='none',tps:()=>current?.camera?.mode===1});

bindHunterMouse({stage:document.querySelector('#app'),hud:root,input,view:()=>current});

let panelKey='';
let showTreeDetail=false;
const names=['通常攻撃','ワールウィンド','突進斬り','盾ガード'];
root.innerHTML=`
  ${gamepadGuide}
  <div class="edge-shade" aria-hidden="true"></div>
  <div id="ground-loot" aria-label="地面のアイテム"></div>
  <div id="damage-numbers" aria-hidden="true"></div>
  <div id="tps-crosshair" aria-hidden="true" hidden></div>
  <section class="vitals" aria-label="キャラクターの状態">
    <div id="player-emblem" class="hunter-seal" aria-hidden="true">${icon('blade')}</div>
    <div class="vital-lines"><div class="vital-caption"><span>Lv. <b id="hunter-level">01</b></span><span id="health-text">—</span></div>
    <div class="health-track" role="progressbar" aria-label="体力"><i id="health-fill"></i></div>
    <div class="xp-track" role="progressbar" aria-label="経験値"><i id="xp-fill"></i></div></div>
  </section>
  <aside id="summon-status" class="summon-status" aria-label="召喚した仲間" hidden></aside>
  <section class="expedition" aria-label="エリアの目標"><p id="night-label">エリア 1</p><h1 id="region-name">灰の森</h1><div><i></i><span id="hunt-objective">探索し、装備を集める</span></div><small id="site-label" hidden></small></section>
  <section id="road" aria-live="polite" hidden>
    <div><span>灯守の参道</span><i id="road-meter"></i><span id="road-step"></span></div>
    <h2 id="road-title"></h2><p><span id="road-arrow" aria-hidden="true">↑</span><kbd id="road-key"></kbd><span id="road-goal"></span></p>
    <button data-key="75" id="road-edit" hidden>技と成長を開く　→</button>
  </section>
  <button id="road-reward" data-key="75" hidden>灯守の参道　踏破　<strong>＋1 SP</strong>　技と成長へ →</button>
  <aside class="map-card" aria-label="灰の森の地図"><span id="minimap-region">ASHWOOD</span><svg viewBox="0 0 100 80" aria-hidden="true"><path class="map-outline" d="M2 2h96v76H2z"/><path class="map-road" d="M2 42Q18 62 35 40T67 33 98 44M43 36v30"/><path class="map-clearing" d="M14 43h12v12H14zM33 30h12v12H33zM53 23h14v14H53zM70 41h14v14H70zM37 56h12v12H37z"/><g class="map-lights"><circle cx="27" cy="46" r="2"/><circle cx="51" cy="28" r="2"/><circle cx="87" cy="48" r="2"/></g><g id="minimap-sites"/><g id="minimap-exits" stroke="#bdb589" fill="#bdb589" stroke-width="1"/><path id="minimap-waypoint" d="M0 -3 3 0 0 3 -3 0Z" fill="#e9d294" stroke="#284633" stroke-width=".6"/><circle id="map-player" r="2.2" cx="20" cy="49"/></svg><small id="minimap-subtitle">灯火の旧街道</small></aside>
  <div class="utility" aria-label="メニュー"><button data-key="73" aria-label="装備袋">${icon('bag')}<span>装備 <kbd>I</kbd></span></button><button data-key="75" aria-label="技と成長">${icon('book')}<span>技 <kbd>K</kbd><b id="tree-sp-badge" hidden></b></span></button><button data-key="71" aria-label="世界地図">${icon('waypoint')}<span>地図 <kbd>G</kbd></span></button><button data-key="79" aria-label="カメラ設定">${icon('eye')}<span>視点 <kbd>O</kbd></span></button><button data-key="27" aria-label="一時停止メニュー">${icon('pause')}<kbd>ESC</kbd></button></div>
  <div class="journey-note"><span>ASHEN REALMS</span><p>装備を集め、技を組み合わせ、未知の領域へ。</p></div>
  <div class="combat-controls">
    <div id="move-stick" role="group" aria-label="仮想移動スティック"><div class="stick-ring"><i class="stick-cross"></i><i id="stick-thumb"></i></div><span>移動</span></div>
    <div class="action-dock">
      <div class="hunter-arts" aria-label="戦闘スキル">
        <button id="guard-button" data-hold="guard" aria-label="盾ガード" title="Fを押して構える。正面120度の攻撃を軽減。構え始めは完全防御。"><span>${icon('shield')}</span><strong>盾ガード</strong><small id="guard-status">F / 長押し</small><i class="guard-reserve"><i id="guard-reserve-fill"></i></i></button>
        <button id="astral-button" data-key="84" aria-label="星落とし" title="Tで照準、地面をクリック／タップして指定。円の中に0.5秒後に落雷。"><span>${icon('lightning')}</span><strong>星落とし</strong><small id="astral-status">T / 位置指定</small></button>
        <button id="dash-strike-button" data-key="86" aria-label="突進斬り" title="Vで踏み込み、敵の手前で止まって斬る。壁で停止、回避で中断。"><span>${icon('blade')}</span><strong>突進斬り</strong><small id="dash-strike-status">V</small></button>
      </div>
      <div class="learned-arts" id="learned-arts" aria-label="習得した技" hidden></div>
      <label class="weapon-picker"><span id="hunter-preset-name"></span> · 武器 <select id="player-weapon" aria-label="プレーヤーの武器"></select><kbd>X</kbd></label>
      <div class="skill-buttons">${names.map((name,i)=>`<button class="skill skill-${i}" ${i===1?'data-hold="whirlwind"':`data-key="${49+i}"`} data-skill="${i}" aria-label="${name}"><kbd>${i<2?`${i+1} / ${i===0?'左':'右'}`:i+1}</kbd><span class="skill-glyph">${icon(['blade','whirl','fire','frost'][i])}<i class="cooldown-sweep"></i></span><strong>${name}</strong><small class="skill-status">使用可能</small><span class="skill-tooltip"></span></button>`).join('')}</div>
      <div class="primary-actions"><button id="attack-button" data-hold="attack" aria-label="通常攻撃"><span id="combo-chain" hidden aria-hidden="true"><i>1</i><i>2</i><i>3</i></span><span id="weapon-icon">${icon('blade')}</span><strong id="weapon-action">斬撃</strong><kbd>J / □</kbd></button><button id="dodge-button" data-key="32" aria-label="回避"><span>${icon('dodge')}</span><strong>回避</strong><small id="dodge-status">SPACE</small></button></div>
    </div>
  </div>
  <div id="target-surface" aria-label="星落としの位置指定" hidden></div>
  <div id="target-hint" role="status" hidden><strong>星落とし</strong><span>地面をクリック／タップして発動</span><button data-key="84" aria-label="位置指定を取り消す">取消 <kbd>ESC</kbd></button></div>
  <button id="chest-prompt" class="waypoint-prompt" data-key="66" aria-label="宝箱を開ける" hidden>${icon('chest')}<span>宝箱を開ける</span><kbd>B</kbd></button>
  <button id="waypoint-prompt" class="waypoint-prompt" data-key="71" aria-label="ウェイポイントを使う" hidden>${icon('waypoint')}<span>ウェイポイント</span><kbd>G</kbd></button>
  <section id="hunter-panel" class="modal-wrap" hidden aria-live="polite"></section>
  <div id="combat-feedback" role="status" hidden></div>
  <div id="damage-edge" aria-hidden="true"></div>
`;
const $=id=>document.getElementById(id);
const renderArts=bindHunterArts({root,input});
const gamepadGuideView=createGamepadGuide(root);
bindTerrainPanel($('hunter-panel'),terrainInput);
const syncCameraPanel=bindCameraPanel($('hunter-panel'),cameraInput);
window.addEventListener('resize',()=>syncCameraViewport($('hunter-panel'),current?.camera?.editing||current?.terrain?.editing));
const inventoryPanel=createInventoryPanel($('hunter-panel'),{input,icon,escape});
$('player-weapon').addEventListener('change',e=>{
  input.tap(88,Number(e.target.value));
  document.querySelector('#app')?.focus({preventScroll:true});
});
$('hunter-panel').addEventListener('change',e=>{
  if(e.target.id==='hunter-preset')input.tap(76,Number(e.target.value));
  if(e.target.hasAttribute('data-hunter-slot'))input.tap(200+Number(e.target.dataset.hunterSlot),Number(e.target.value));
});
const setText=(id,value)=>{const e=$(id);if(e.textContent!==String(value))e.textContent=String(value);};
const stick=$('move-stick');
const clear=()=>{input.clear();virtualStick.reset();$('stick-thumb').style.transform='translate(0,0)';root.querySelectorAll('[data-pressed]').forEach(e=>e.removeAttribute('data-pressed'));};

for(const event of ['mousedown','mouseup','touchstart','touchmove','touchend','touchcancel']) root.addEventListener(event,e=>e.stopPropagation(),{passive:true});
// Keep actual keyboard controls working when focus is on a HUD button.
root.addEventListener('keydown',e=>{if(e.target instanceof HTMLButtonElement && ['Space','Enter'].includes(e.code))e.stopPropagation();});
root.addEventListener('keyup',e=>{if(e.target instanceof HTMLButtonElement && ['Space','Enter'].includes(e.code))e.stopPropagation();});

const virtualStick=bindVirtualStick(stick, {
  input: controls,
  radius: 48,
  enabled: () => !current?.paused && current?.menu === 'none',
  center: () => {
    const rect=stick.querySelector('.stick-ring').getBoundingClientRect();
    return {x:rect.x+rect.width/2,y:rect.y+rect.height/2};
  },
  onChange: vector => {
    $('stick-thumb').style.transform=`translate(${vector.x*36}px,${vector.y*36}px)`;
  },
});

function activate(button,e){
  if(button.disabled)return;
  const selection=Number(button.dataset.selection??-1);
  if(button.dataset.hold){if(button.dataset.hold!=='whirlwind')input.tap(hunterHeldActionKey(button.dataset.hold));input.hold(e.pointerId,button.dataset.hold);button.setPointerCapture(e.pointerId);button.dataset.pressed='';}
  else if(button.dataset.key)input.tap(Number(button.dataset.key),selection);
}
root.addEventListener('pointerdown',e=>{
  const b=e.target.closest('button');if(!b)return;
  e.stopPropagation();
  if(b.closest('.combat-controls')){e.preventDefault();activate(b,e);}
});
for(const type of ['pointerup','pointercancel','lostpointercapture'])root.addEventListener(type,e=>{input.release(e.pointerId);e.target.closest('button')?.removeAttribute('data-pressed');});
root.addEventListener('click',e=>{
  const b=e.target.closest('button');if(!b||b.disabled||b.closest('[data-inventory-view]'))return;
  if(b.closest('.combat-controls') && e.detail!==0)return;
  e.preventDefault();e.stopPropagation();
  if(b.dataset.hold==='whirlwind')return;
  if(b.hasAttribute('data-tree-return')){
    const node=$('hunter-panel').querySelector('[data-tree-node][aria-pressed=true]');
    node?.focus({preventScroll:true});node?.scrollIntoView({block:'center'});return;
  }
  if(b.dataset.key==='0'){
    showTreeDetail=b.hasAttribute('data-tree-node')&&matchMedia('(max-width:760px)').matches;
    if(showTreeDetail&&current?.cursor===Number(b.dataset.selection)){
      $('hunter-panel').querySelector('.tree-detail')?.scrollIntoView({block:'start'});showTreeDetail=false;return;
    }
    input.select(Number(b.dataset.selection));return;
  }
  input.tap(b.dataset.hold?(hunterHeldActionKey(b.dataset.hold)):Number(b.dataset.key),Number(b.dataset.selection??-1));
});
// Keyboard activation of the focused channel button also follows hold/release.
root.addEventListener('keydown',e=>{
  if(!['whirlwind','skull'].includes(e.target?.dataset?.hold)||!['Space','Enter'].includes(e.code))return;
  e.preventDefault();e.stopPropagation();
  if(!e.repeat&&!e.target.disabled)input.hold(-51,e.target.dataset.hold);
});
root.addEventListener('keyup',e=>{
  if(['Space','Enter'].includes(e.code))input.release(-51);
});
root.addEventListener('focusout',()=>input.release(-51));
window.addEventListener('keyup',e=>{
  const slot=hunterDigitSlot(e.code);
  if(slot>=0){input.release(-2100-slot);e.preventDefault();}
});
window.addEventListener('blur',()=>{inventoryPanel.cancelDrag();clear();});
const heldKeyboardCodes=new Set([
  'KeyW','KeyA','KeyS','KeyD','KeyQ','KeyE','KeyR','KeyJ','KeyM','KeyF',
  'ArrowUp','ArrowDown','ArrowLeft','ArrowRight','ShiftLeft','ShiftRight',
  'Digit7','F2','F3','F4','F5',
]);
// Discrete keys are intents, retained until a simulation tick consumes them.
// A short key tap must survive a busy GPU frame just like a touch button tap.
// Capture owned commands before runtime listeners, regardless of module load order.
// Keyup still reaches the runtime so an earlier physical press can always clear.
window.addEventListener('keydown',e=>{
  if(current?.menu==='inventory'&&inventoryPanel.handleKeyDown(e)){e.preventDefault();e.stopImmediatePropagation();return;}
  if(e.code==='Escape' && !e.ctrlKey && !e.metaKey && !e.altKey){
    e.preventDefault();e.stopImmediatePropagation();
    if(!e.repeat)input.tap(27);
    return;
  }
  if(e.ctrlKey || e.metaKey || e.altKey || e.target?.isContentEditable || e.target?.closest?.('input,textarea,select'))return;
  if(e.target instanceof HTMLButtonElement && ['Space','Enter'].includes(e.code))return;
  const slotIndex=hunterDigitSlot(e.code);
  if(slotIndex>=0&&current?.mode==='playing'&&!current.paused&&current.menu==='none'){
    e.preventDefault();e.stopImmediatePropagation();
    if(!e.repeat){
      pressHunterSlot(input,current,slotIndex,-2100-slotIndex);
    }
    return;
  }
  const keys={Space:32,Enter:13,Escape:27,KeyP:80,KeyH:72,KeyI:73,KeyK:75,KeyG:71,KeyB:66,KeyO:79,KeyN:78,KeyZ:90,KeyX:88,KeyC:67,KeyT:84,KeyV:86,Digit1:49,Digit3:51,Digit4:52,Digit5:53,Digit6:54,Digit8:56};
  if(current?.menu==='inventory')keys.KeyE=69;
  const code=keys[e.code];
  if(!code){
    // Held keys still reach the engine, but must not invoke native text input
    // (and its warning bell on macOS), including auto-repeat and HUD focus.
    if(heldKeyboardCodes.has(e.code))e.preventDefault();
    return;
  }
  e.preventDefault();e.stopImmediatePropagation();
  if(!e.repeat)input.tap(code);
},true);
window.addEventListener('resize',()=>{inventoryPanel.cancelDrag();clear();});
document.addEventListener('visibilitychange',()=>{if(document.hidden){inventoryPanel.cancelDrag();clear();}});

let previousPanelState="";
function panel(hud){
  const state=hud.mode!=='playing'?hud.mode:hud.terrain?.editing?'terrain':hud.camera?.editing?'camera':hud.menu!=='none'?hud.menu:hud.paused?'pause':'';
  if(!state&&previousPanelState===''&&panelKey!=='')return;
  const signature=JSON.stringify([state,hud.journey,state==='terrain'?hud.terrain?.revision:null,hud.camera?.mode,hud.preset,hud.skills.map(s=>s.key),hud.paused,hud.muted,hud.skill_points,hud.cursor,hud.inventory,hud.equipment,hud.inventory_grid,state==='waypoints'?hud.atlas:null,hud.nodes,hud.offers,state==='title'?hud.save_slots:null,hud.save_notice,hud.save_delete_slot]);
  if(signature===panelKey){if(state==='camera')syncCameraPanel(hud.camera);return;}panelKey=signature;
  const el=$('hunter-panel');el.hidden=!state;
  el.setAttribute('aria-live',state==='inventory'||state==='camera'||state==='terrain'?'off':'polite');
  el.classList.toggle('inventory-open',state==='inventory');
  el.classList.toggle('camera-open',state==='camera'||state==='terrain');
  document.body.classList.toggle('camera-editor-open',state==='camera'||state==='terrain');
  root.dataset.blocked=state?'true':'false';
  const changed=state!==previousPanelState;
  previousPanelState=state;
  if(changed){cameraInput.clear();terrainInput.clear();}
  if(state!=='inventory')inventoryPanel.close();
  if(!state){
    syncCameraViewport(el,false);
    if(changed){clear();document.querySelector('#app')?.focus({preventScroll:true});}
    return;
  }
  const oldPanel=el.querySelector('.hunter-panel');
  const scrollTop=changed?0:(oldPanel?.scrollTop??0);
  const focusedKey=el.contains(document.activeElement)?document.activeElement.dataset.key:undefined;
  const focusedName=el.contains(document.activeElement)?document.activeElement.dataset.focus:undefined;
  const focusedTree=el.contains(document.activeElement)&&document.activeElement.hasAttribute('data-tree-node');
  // Changing a slot re-renders the editor. Retain any further queued edits.
  if(changed||state!=='skills')clear();
  const close=`<button class="close-panel" data-key="27" aria-label="${hud.paused?'一時停止メニューに戻る':'閉じる'}">${hud.paused?'←':'×'}</button>`;
  const heading=(eyebrow,title)=>`<p class="eyebrow">${eyebrow}</p><h2>${title}</h2>`;
  let body='';
  if(state==='title')body=renderSaveSelect(hud,{escape});
  if(state==='character_select')body=renderStartingBuilds(hud,{icon,escape});
  if(state==='gameover')body=`${heading('RETURN TO WAYPOINT','戦闘不能')}<p class="panel-description">装備と成長、探索の記録は残っています。<br>${escape(hud.respawn_region)}のウェイポイントから再開できます。</p><button class="begin-button" data-key="13">ウェイポイントから再開 →</button>`;
  if(state==='pause')body=`<div class="pause-mark">${icon('pause')}</div>${heading('PAUSED','一時停止')}<p class="panel-description">ゲームの進行を停止しています。装備やスキルを確認できます。</p><div class="pause-actions"><button class="begin-button" data-key="27" data-autofocus>冒険を再開する <kbd>ESC</kbd></button><button data-key="73">${icon('bag')}<span>装備袋</span><kbd>I</kbd></button><button data-key="75">${icon('book')}<span>技と成長</span><kbd>K</kbd></button><button data-key="71">${icon('waypoint')}<span>世界地図</span><kbd>G</kbd></button><button data-key="79">${icon('eye')}<span>カメラ設定</span><kbd>O</kbd></button>${hud.terrain?.enabled?'<button data-key="78"><span>地形実験</span><kbd>N</kbd></button>':''}<label class="preset-picker">武器と技のプリセット<select id="hunter-preset" aria-label="武器と技のプリセット" data-focus="preset" ${hud.weapon_locked||hud.attack_remaining>0?'disabled':''}>${hud.presets.map((name,i)=>`<option value="${i}" ${hud.preset===i?'selected':''}>${escape(name)}</option>`).join('')}</select><small>武器と4枠を切替。初期ビルド・装備品・成長は保持。未習得の技はツリーで解放</small></label><button data-key="72"><span>セーブして選択画面へ</span><kbd>H</kbd></button><button data-key="77" aria-label="サウンド" aria-pressed="${!hud.muted}"><span>サウンド</span><strong>${hud.muted?'OFF':'ON'}</strong><kbd>M</kbd></button></div><p class="pause-hint">メニューを確認している間も一時停止します。</p><p class="save-notice" role="status">${escape(hud.save_notice)}</p>`;
  if(state==='camera')body=renderCameraPanel(hud.camera);
  if(state==='terrain')body=renderTerrainPanel(hud.terrain);
  if(state==='inventory')body=`${close}${inventoryPanel.render(hud.inventory_grid)}`;
  if(state==='waypoints')body=`${close}${renderWorldMap(hud,{icon,escape})}`;
  if(state==='skills'&&hud.journey&&hud.journey!=='free')body=`${close}${renderHunterSlotEditor(hud,{escape,icon})}${hud.tutorial?'':renderSkillTree(hud,{icon,escape})}`;
  else if(state==='skills')body=`${close}${renderHunterSlotEditor(hud,{escape})}${renderSkillTree(hud,{icon,escape})}<div class="tree-guide"><h3>戦闘中の操作</h3><div class="skill-guide">${hud.skills.map((s,i)=>`<article>${icon(s.glyph)}<div><strong><kbd>${i+1}</kbd> ${escape(s.name)}</strong><p>${escape(s.description)}</p></div></article>`).join('')}</div><p class="panel-description">左クリックでスロット1、右クリックでスロット2。長押しの技は離すと停止。<br>C / V · 突進斬り、F · 盾ガード、T · 星落とし。<br>Q / E または中ボタンドラッグでカメラ回転。</p></div>`;
  if(state==='levelup')body=`${heading('LEVEL UP','新たな力を選ぶ')}<p class="panel-description">スキルをひとつ選ぶと冒険を再開します。</p><div class="oath-list">${hud.offers.map((name,i)=>`<button data-key="13" data-selection="${i}" class="${hud.cursor===i?'selected':''}">${icon('book')}<strong>${escape(name)}</strong><span>→</span></button>`).join('')}</div>`;
  el.innerHTML=`<div class="hunter-panel panel-${state}" role="dialog" aria-modal="true" aria-label="${state==='pause'?'一時停止メニュー':state==='camera'?'カメラ設定':state==='terrain'?'地形実験':state}">${body}</div>${state==='inventory'?'<div class="inv-drop-zone" aria-hidden="true">外側にドラッグして捨てる</div>':''}`;
  el.querySelector('.hunter-panel').scrollTop=scrollTop;
  syncCameraViewport(el,state==='camera'||state==='terrain');
  if(hud.paused||['title','character_select','gameover','levelup','skills','inventory','waypoints'].includes(state)){
    let focus=null;
    if(!changed&&focusedTree)focus=el.querySelector(`[data-tree-node][data-selection="${hud.cursor}"]`);
    else if(!changed&&focusedName)focus=el.querySelector(`[data-focus="${focusedName}"]:not(:disabled)`);
    else if(!changed&&focusedKey)focus=el.querySelector(`[data-key="${focusedKey}"]:not(:disabled)`);
    (focus??el.querySelector('[data-autofocus],button:not(:disabled)'))?.focus({preventScroll:true});
  }
  if(showTreeDetail&&state==='skills'){el.querySelector('.tree-detail')?.scrollIntoView({block:'start'});showTreeDetail=false;}
}

let previousHp=null;
const damageLabels=[];
const renderSummons=createSummonStatus($('summon-status'),icon);
const renderLoot=createLootLabels($('ground-loot'),{input,enabled:()=>current?.mode==='playing'&&!current.paused&&current.menu==='none'&&!current.arts?.targeting&&!current.camera?.editing&&!current.terrain?.editing});
function renderDamage(combat){
  const entries=combat?.damage??[];
  while(damageLabels.length<entries.length){const el=document.createElement('span');el.className='damage-number';$('damage-numbers').append(el);damageLabels.push(el);}
  for(let i=0;i<damageLabels.length;i++){
    const el=damageLabels[i],v=entries[i];el.hidden=!v;
    if(!v)continue;
    const value=String(v.amount);if(el.textContent!==value)el.textContent=value;
    el.classList.toggle('player-damage',v.player);
    el.style.left=`${v.x}%`;el.style.top=`${v.y}%`;
    el.style.opacity=v.alpha;el.style.transform=`translate(-50%,-50%) scale(${v.scale})`;
  }
}
// Additive effects test against terrain and characters. Their transparent
// corners must never write depth over the sparks that follow in the same batch.
let configuredGPU;
function configureEmbers(gpu) {
  if (!gpu || configuredGPU===gpu) return;
  setShaderRasterState(gpu,122,{depthWriteEnabled:false,cullMode:'none'});
  configuredGPU=gpu;
}
let renderedGamepadActive=null;
function render(hud){
  configureEmbers(globalThis.__kaguraWebRuntime?.webgpu);
  renderedGamepadActive=input.gamepadActive();
  renderDamage(hud.combat);
  current=hud;
  renderLoot(hud.loot??[]);
  root.dataset.mode=hud.mode;
  renderRoad(hud);
  const weapons=$('player-weapon');
  if(!weapons.options.length)weapons.replaceChildren(...hud.weapons.map((name,index)=>new Option(name,String(index))));
  if(weapons.value!==String(hud.weapon_index))weapons.value=String(hud.weapon_index);
  weapons.disabled=hud.mode!=='playing'||hud.paused||hud.menu!=='none'||hud.weapon_locked;
  $('attack-button').title=hud.weapon_index===3?'前方の敵を緩く追う魔法弾。敵を外すと直進し、壁に当たると消える。':'';
  const combo=$('combo-chain'),step=hud.combat?.combo_step??0;
  combo.hidden=step===0;
  if(step){
    combo.dataset.active=String(!!hud.combat.combo_active);
    combo.dataset.recovery=String(!!hud.combat.combo_recovery);
    [...combo.children].forEach((pip,i)=>pip.dataset.current=String(i+1===step));
    $('attack-button').title=`${hud.combat.combo_active?'':'次：'}${['横薙ぎ ×1.0','返し斬り ×1.4','叩き斬り ×2.6'][step-1]}。1・2段目は踏み込み、3段目は高威力だが攻撃後の隙が長い。`;
  }
  setText('hunter-preset-name',hud.preset_name);
  renderSummons(hud);
  setText('weapon-action',hud.weapon_action);
  if($('weapon-icon').dataset.weapon!==String(hud.weapon_index)){
    $('weapon-icon').innerHTML=icon(['blade','spear','fist','fire','bow'][hud.weapon_index]);
    $('player-emblem').innerHTML=$('weapon-icon').innerHTML;
    $('weapon-icon').dataset.weapon=String(hud.weapon_index);
  }
  setText('hunter-level',String(hud.level).padStart(2,'0'));
  setText('health-text',`${Math.max(0,hud.hp)} / ${hud.max_hp}`);
  const life=`${Math.max(0,hud.hp/hud.max_hp)*100}%`;
  $('health-fill').style.width=life;
  $('player-emblem').style.setProperty('--life',life);
  const health=root.querySelector('.health-track');health.setAttribute('aria-valuenow',hud.hp);health.setAttribute('aria-valuemax',hud.max_hp);
  $('xp-fill').style.width=`${Math.min(1,hud.xp/Math.max(1,hud.next_xp))*100}%`;
  root.querySelector('.xp-track').setAttribute('aria-valuenow',hud.xp);
  root.querySelector('.xp-track').setAttribute('aria-valuemax',hud.next_xp);
  if(hud.atlas){
    $('minimap-waypoint').setAttribute('transform',`translate(${hud.atlas.waypoint_x} ${hud.atlas.waypoint_z})`);
    const exits=$('minimap-exits');
    if(exits.dataset.region!==String(hud.atlas.current)){
      exits.dataset.region=String(hud.atlas.current);
      const active=hud.atlas.regions[hud.atlas.current];
      exits.innerHTML=hud.atlas.regions.filter(r=>Math.abs(r.x-active.x)+Math.abs(r.z-active.z)===1).map(r=>{
        const dx=r.x-active.x,dz=r.z-active.z;
        const x=dx<0?2:dx>0?98:50,z=dz<0?2:dz>0?78:40;
        const startX=dx<0?20:dx>0?80:50,startZ=dz<0?30:dz>0?40:40;
        return `<g><title>${escape(r.name)}への道</title><path d="M${startX} ${startZ}L${x} ${z}"/><circle cx="${x}" cy="${z}" r="1.6"/></g>`;
      }).join('');
    }

    setText('region-name',hud.atlas.name);setText('minimap-region',hud.atlas.name);setText('minimap-subtitle',hud.atlas.subtitle);
    root.querySelector('.map-card').setAttribute('aria-label',`${hud.atlas.name}の地図`);
  }
  const exploration=hud.exploration;
  const canOpenChest=exploration?.nearby_chest>=0&&!hud.arts?.targeting&&hud.mode==='playing'&&!hud.paused&&hud.menu==='none';
  $('chest-prompt').hidden=!canOpenChest;
  $('site-label').hidden=!exploration?.site_name;
  setText('site-label',exploration?.site_name??'');
  if(exploration){
    root.querySelector('.map-road').setAttribute('d',exploration.road_path);
    const sites=$('minimap-sites'),signature=JSON.stringify(exploration.chests);
    if(sites.dataset.signature!==signature){
      sites.dataset.signature=signature;
      sites.innerHTML=exploration.chests.map(c=>`<g transform="translate(${c.x} ${c.z})" opacity="${c.opened&&hud.atlas?.generation<2 ? 0.35 : 1}"><title>${escape(c.name)}${c.opened?(hud.atlas?.generation>=2?'（帰還地点）':'（開封済み）'):''}</title><path d="${c.kind==='camp'?'M-3 2 0-3 3 2Z':'M-2-2h4v4h-4Z'}" fill="#d9b76f" stroke="#252c24" stroke-width=".7"/></g>`).join('');
    }
  }
  $('waypoint-prompt').hidden=canOpenChest||hud.arts?.targeting||!hud.atlas?.near_waypoint||hud.mode!=='playing'||hud.paused||hud.menu!=='none';
  setText('night-label',`エリア ${hud.floor} · EXPLORATION`);
  setText('hunt-objective',hud.atlas?.generation>=2?`帰還地点 ${exploration.chests.filter(c=>c.opened).length} / 4 · 宝箱を探す`:`探索し、装備を集める · 敵 ${hud.remaining}`);
  $('map-player').setAttribute('cx',hud.map_x);$('map-player').setAttribute('cy',hud.map_z);
  hud.skills.forEach((skill,i)=>{
    const b=root.querySelector(`[data-skill="${i}"]`),status=skillStatus(skill);
    b.hidden=skill.key===0&&!!hud.tutorial;
    const channel=skill.hold==='whirlwind',whirling=channel&&hud.arts?.whirling;
    if(b.dataset.action!==String(skill.key)){
      b.dataset.action=String(skill.key);
      b.dataset.glyph=skill.glyph;
      if(skill.hold){b.dataset.hold=skill.hold;delete b.dataset.key;}
      else {b.dataset.key=String(skill.key);delete b.dataset.hold;b.removeAttribute('aria-pressed');}
      b.querySelector('.skill-glyph svg').outerHTML=icon(skill.glyph);
      b.querySelector('strong').textContent=skill.name;
    }
    const label=skill.key===0?'K で設定':whirling?'回転中 · 離すと停止':channel&&!status.disabled?'長押しで回転':status.label;
    const holding=whirling||(skill.hold==='guard'&&hud.arts?.guarding)||(skill.hold==='attack'&&hud.attack_remaining>0)||(skill.hold==='skull'&&input.isHeld('skull'));
    b.disabled=(!holding&&(status.disabled||hud.weapon_locked)) || hud.arts?.targeting || hud.paused || hud.menu!=='none';
    if(channel)b.setAttribute('aria-pressed',String(!!whirling));
    b.style.setProperty('--cooldown',`${status.progress}turn`);
    b.querySelector('.skill-status').textContent=hud.weapon_locked&&!whirling&&!status.disabled?'動作中':label;
    b.querySelector('.skill-tooltip').textContent=skill.description;
    b.setAttribute('aria-label',`${skill.name} · ${label}`);
  });
  setText('dodge-status',hud.dodge>0?`${(hud.dodge/60).toFixed(1)}s`:'SPACE');
  $('dodge-button').hidden=!!hud.tutorial&&!hud.tutorial.can_dodge;
  $('dodge-button').disabled=hud.dodge>0||$('dodge-button').hidden;
  if(previousHp!==null && hud.hp<previousHp)$('damage-edge').animate([{opacity:1},{opacity:0}],{duration:450});
  previousHp=hud.hp;
  const arts=$('learned-arts');
  const artsKey=hud.extra_skills.map(s=>s.key).join(',');
  if(arts.dataset.keys!==artsKey){
    arts.dataset.keys=artsKey;
    arts.innerHTML=hud.extra_skills.map(s=>`<button data-key="${s.key}" aria-label="${escape(s.name)}"><span>${icon(s.glyph)}</span><strong>${escape(s.name)}</strong><small></small></button>`).join('');
  }
  arts.hidden=!hud.extra_skills.length;
  hud.extra_skills.forEach((s,i)=>{
    const button=arts.children[i];
    button.disabled=s.remaining>0||hud.paused||hud.menu!=='none'||hud.weapon_locked||hud.attack_remaining>0;
    button.querySelector('small').textContent=s.remaining>0?`${(s.remaining/60).toFixed(1)}s`:String.fromCharCode(s.key);
  });
  $('tree-sp-badge').hidden=hud.skill_points===0;
  setText('tree-sp-badge',`${hud.skill_points} SP`);
  $('tps-crosshair').hidden=!hud.camera?.crosshair||hud.menu!=='none';
  renderArts(hud);
  $('astral-button').hidden=hud.skills.some(s=>s.key===84);
  panel(hud);
  gamepadGuideView.render(hud,input.gamepadActive());
}
const hudSections=createDependencyGate();
function patch(delta){
  const hud=applyObjectPatch(current,delta);
  globalThis.__ashenHud=hud;
  // Metadata used by diagnostics changes independently of visible HUD inputs.
  const dependencies=Object.keys(hud).filter(key=>!['resting_enemies','waking_enemies'].includes(key)).map(key=>hud[key]);
  if(hudSections([...dependencies,input.gamepadActive()]))render(hud);
  else current=hud;
}
function refreshInput(){
  if(current&&renderedGamepadActive!==input.gamepadActive())render(current);
}
globalThis.__ashenUI=Object.freeze({version:1,render,patch,refreshInput});

// Keep keyboard navigation inside the stopped menu, including its submenus.
$('hunter-panel').addEventListener('keydown',e=>{
  if(e.code!=='Tab'||e.currentTarget.hidden)return;
  const buttons=[...e.currentTarget.querySelectorAll('button:not(:disabled):not([tabindex="-1"]),select:not(:disabled),input:not(:disabled),a[href]')];
  const first=buttons[0],last=buttons.at(-1);
  if(e.shiftKey&&document.activeElement===first){e.preventDefault();last?.focus();}
  else if(!e.shiftKey&&document.activeElement===last){e.preventDefault();first?.focus();}
});

// Sample in the simulation input phase, using the engine's once-per-frame snapshot.
const gamepad=createHunterGamepad({reader:createGamepadReader(),input,camera:cameraInput,view:()=>current,
  inventory:(action,value)=>inventoryPanel.handleGamepad(action,value),
  navigate:direction=>navigateGamepadMenu($('hunter-panel'),direction),
  confirm:()=>{
    const panel=$('hunter-panel');
    const focused=panel.contains(document.activeElement)?document.activeElement:null;
    const button=focused?(focused.matches('button:not(:disabled)')?focused:null):panel.querySelector('[data-autofocus],button:not(:disabled)');
    button?.click();
  },
  status:(frame,active)=>gamepadGuideView.status(frame,active),
});
globalThis.__ashenGamepad=gamepad;
window.addEventListener('blur',()=>gamepad.reset());
document.addEventListener('visibilitychange',()=>{if(document.hidden)gamepad.reset();});

function renderRoad(hud){
  const lesson=hud.tutorial,stage=hud.journey??'free';
  const reward=$('road-reward');
  if(stage==='adventure'&&root.dataset.journey==='gate'){
    reward.hidden=false;
    reward.animate([{opacity:0},{opacity:1,offset:.08},{opacity:1,offset:.9},{opacity:0}],5000)
      .onfinish=()=>{reward.hidden=true;};
  }else if(stage!=='adventure'||hud.menu!=='none'||hud.paused||hud.mode!=='playing'){
    reward.hidden=true;
  }
  root.dataset.journey=stage;
  root.dataset.road=String(!!lesson);
  $('road').hidden=!lesson||hud.mode!=='playing'||hud.menu!=='none'||hud.paused;
  if(!lesson)return;
  const controls={
    beacon:['WASD','左スティック','左下のスティック'],
    strike:['左クリック / 1','X / □','通常攻撃'],
    dodge:['SPACE','B / ○','回避'],
    court:['WASD','左スティック','移動'],
    art:['右クリック / 2','RT / R2','技の 2 枠目'],
    bind:['K','Menu','技'],
  };
  const index=input.gamepadActive()?1:matchMedia('(pointer:coarse)').matches?2:0;
  const hint=controls[stage]?.[index];
  $('road-key').hidden=!hint;
  setText('road-key',hint??'');
  setText('road-title',lesson.title);
  setText('road-step',String(lesson.step).padStart(2,'0')+' / '+String(lesson.total).padStart(2,'0'));
  setText('road-goal',lesson.objective+(['pack','clear'].includes(stage)?` ・ 残り ${hud.remaining}`:''));
  $('road-meter').style.setProperty('--progress',lesson.step*100/lesson.total+'%');
  const arrow=$('road-arrow');
  arrow.hidden=!['beacon','court','gate','pack','clear','strike'].includes(stage);
  arrow.style.transform=`rotate(${lesson.bearing}rad)`;
  $('road-edit').hidden=stage!=='bind';
}

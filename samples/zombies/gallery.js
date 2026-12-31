// Keep this viewer usable when the folder is opened directly from disk.
// Only the selected AVIF plays. All 28 thumbnails share one contact sheet.
const cast = [
  ['avg_worker', 'The worker', 'Walker', 'Watch the weight shift under the overalls. The shoulders roll forward, then the neck follows through into the bite.'],
  ['avg_jacket', 'The jacket', 'Walker', 'The missing jaw leaves the neck exposed. Watch the right shoulder wind back before the swing.'],
  ['avg_vest', 'The undershirt', 'Walker', 'Bare feet and a ruined shoulder give this walker an uneven stride. The left hand comes up from below.'],
  ['avg_suit', 'The mourner', 'Walker', 'Earth still clings to the suit. Both hands rise together as the chest tips past the planted foot.'],
  ['avg_maimed', 'The amputee', 'Walker', 'The left arm ends above the elbow. The hips counter the weight of the surviving arm as it swings.'],
  ['avg_crawler', 'The crawler', 'Crawler', 'The forearms take turns carrying the chest. The body drags behind until the next reach.'],
  ['thin_ribs', 'Bare ribs', 'Runner', 'A lean runner with an open left flank. Watch the arm drop on the last step before the right hook.'],
  ['thin_jaw', 'Slack jaw', 'Runner', 'A torn jersey, a broken jaw and a bare right forearm. The blow comes from the opposite side.'],
  ['thin_lurker', 'The lurker', 'Ambusher', 'The pale scalp stays low. A short approach leads into a flat leap and a two-handed strike.'],
  ['fem_blouse', 'The blouse', 'Walker', 'The hem swings over a crooked stride. A low left shoulder rises into the strike.'],
  ['fem_sport', 'The athlete', 'Runner', 'In a torn tracksuit, the runner leans into the turn. Watch the right arm throw the torso off balance.'],
  ['fem_scream', 'The screamer', 'Caller', 'Grey hair and a split mouth. The back arches before the call brings more attackers into the yard.'],
  ['fat_shirt', 'Burst seams', 'Heavy', 'The belly stretches a torn shirt. The feet take short steps under a side-to-side sway.'],
  ['fat_bare', 'The swollen', 'Heavy', 'The hips lead each step. The chest takes longer to stop, pulling both arms forward into the blow.'],
  ['brute', 'The Brute', 'Boss', 'Bone plates cover the larger arm. Both hands go overhead before the full weight of the body lands on the ground.'],
  ['siren', 'The Siren', 'Boss', 'Long fingers and wet black hair trail the run. The whole spine arches back into the cry.'],
  ['glutton', 'The Glutton', 'Boss', 'Watch the deep fold at the waist. The upper body contracts before it launches acid.'],
  ['sprinter', 'The sprinter', 'Specialist', 'Look for a flash of orange. With a clear approach the sprinter can cover almost thirteen metres in a single burst.'],
  ['jumper', 'The jumper', 'Specialist', 'It can launch from 9.5 metres away. Step out of the landing line or retreat beneath a low ceiling.'],
  ['frog', 'Bog frog', 'Specialist', 'A low jump, a crouched landing and a snap of the jaws. Watch for another hop after the bite.'],
  ['vomit', 'The spewer', 'Specialist', 'The stomach contracts before a stream of acid leaves the mouth. Move away from the pool where it lands.'],
  ['gas', 'Fume carrier', 'Specialist', 'The mask vents a cloud that poisons anyone caught inside. Get clear of its 3.6-metre radius for five seconds.'],
  ['sharkhead', 'Sharkhead', 'Specialist', 'At half health its run quickens to 6.8 metres per second. The lower jaw opens just before the bite.'],
  ['chainsawhead', 'Chainsaw head', 'Specialist', 'The chain runs around a steel guide above the visor. Even with both hands gone, the motor can cut through a barricade.'],
  ['pinhead', 'Pinhead giant', 'Specialist', 'Follow the shoulders under the fan of iron pins. Dodge the charge sideways before the two-handed slam.'],
  ['succubus', 'Succubus', 'Specialist', 'The wings close as the head dives forward. A successful bite restores the health it takes from the survivor.'],
  ['incubus', 'Incubus', 'Specialist', 'The call restores up to 22 health points each to five nearby wounded allies. Bosses are immune to the rally.'],
  ['witch', 'Swamp witch', 'Specialist', 'A green flash lights the antlers. The call brings six more attackers out of the fields.'],
];

const byId = id => document.getElementById(id);
// A file: link can replace the viewer when the browser ignores download.
// Keep the roster open and show the local original in a separate tab.
const fileLink = byId('download');
const fromDisk = location.protocol === 'file:';
if (fromDisk) {
  fileLink.removeAttribute('download');
  fileLink.target = '_blank';
  fileLink.rel = 'noopener';
  fileLink.querySelector('span').textContent = 'Open AVIF';
  fileLink.querySelector('path').setAttribute('d', 'M14 4h6v6M20 4l-10 10M10 5H4v15h15v-6');
}
const group = index => index < 14 ? 'Common' : index < 17 ? 'Bosses' : 'Specialists';
const num = n => String(n).padStart(2, '0');
const deepLink = () => cast.findIndex(([id]) => '#' + id === location.hash);
const modes = ['All', 'Common', 'Bosses', 'Specialists'];
let current = Math.max(deepLink(), 0);
let visible = cast.map((_, n) => n);
let plate = matchMedia('(prefers-reduced-motion: reduce)').matches;
let load = 0;
const title = () => plate ? 'Four views' : 'Motion';
const alternate = {
  thin_lurker: 'Leap', jumper: 'Leap', frog: 'Hop', sprinter: 'Burst',
  sharkhead: 'Rush', brute: 'Roar', pinhead: 'Charge',
};
let angle = -1;
const angles = Array.from({length: 4}, (_, i) => {
  const b = document.createElement('button');
  b.type = 'button';
  b.onclick = () => focusAngle(i === angle ? -1 : i);
  byId('angles').append(b);
  return b;
});

// Keep the selected angle while paging through the cast.
function focusAngle(index) {
  const labels = ['Front', alternate[cast[current][0]] || 'Side', 'Back', 'Action'];
  angle = index;
  const media = byId('media');
  media.classList.toggle('single', angle >= 0);
  if (angle >= 0) media.style.setProperty('--origin', (angle % 2 ? 'right' : 'left') + (angle < 2 ? ' top' : ' bottom'));
  for (const [i, b] of angles.entries()) {
    b.hidden = angle >= 0 && angle !== i;
    b.setAttribute('aria-pressed', String(angle === i));
    b.title = angle >= 0 ? 'Four views (Esc)' : labels[i] + ' (' + (i + 1) + ')';
    b.setAttribute('aria-label', b.title);
  }
  byId('rate').textContent = plate ? (labels[angle] || '4 angles') : '30 FPS';
}


function select(n, address = true) {
  current = n;
  const [id, name, kind, story] = cast[n];
  const code = num(n + 1);
  byId('number').textContent = code + ' / ' + kind + (n >= 17 ? ' · Local expansion' : '');
  byId('name').textContent = name;
  byId('story').textContent = story;
  byId('counter').innerHTML = num(visible.indexOf(n) + 1) + ' <small>/ ' + num(visible.length) + '</small>';
  fileLink.href = id + '.avif';
  if (!fromDisk) fileLink.download = id + '.avif';
  fileLink.setAttribute('aria-label', fromDisk ? 'Open AVIF in a new tab – ' + name : 'Save AVIF – ' + name);
  byId('angles').hidden = true;
  byId('motion').setAttribute('aria-pressed', String(!plate));
  byId('plate').setAttribute('aria-pressed', String(plate));
  byId('errors').textContent = '';
  for (const [j, b] of tiles.entries()) b.setAttribute('aria-current', String(j === n));
  document.title = name + ' · Infected · Kalkūnes iela 16';
  if (address && location.hash !== '#' + id) {
    try { history.replaceState(null, '', '#' + id); }
    catch { location.hash = id; }
  }
  describe(n);
  const token = ++load;
  const image = new Image();
  image.alt = name + '. ' + (plate ? 'Front, alternate, rear and action views.' : 'Full turn and close view in motion.');
  image.onload = () => {
    if (token !== load) return;
    byId('media').classList.toggle('stills', plate);
    byId('media').replaceChildren(image);
    byId('angles').hidden = !plate;
    focusAngle(plate ? angle : -1);
  };
  image.onerror = () => {
    if (token !== load) return;
    byId('media').replaceChildren();
    byId('errors').textContent = plate ? 'Keep the plates folder beside this page.' :
      'Cannot show this AVIF. Try Four views or save the animation.';
  };
  image.src = plate ? 'plates/' + id + '.webp' : id + '.avif';
}

function describe(n) {
  byId('label').textContent = n === current ? 'Blender / ' + title() : num(n + 1) + ' / ' + cast[n][1];
}

function filter(mode) {
  visible = [];
  for (const [n, b] of tiles.entries()) {
    b.hidden = mode !== 'All' && group(n) !== mode;
    if (!b.hidden) visible.push(n);
  }
  for (const [n, b] of tabs.entries()) b.setAttribute('aria-pressed', String(modes[n] === mode));
  select(visible.includes(current) ? current : visible[0]);
}

function step(direction) {
  const offset = (visible.indexOf(current) + direction + visible.length) % visible.length;
  select(visible[offset]);
}

function enlarge(on) {
  document.body.classList.toggle('enlarged', on);
  const b = byId('expand');
  b.setAttribute('aria-pressed', String(on));
  b.title = on ? 'Return to roster (Esc)' : 'Enlarge';
  b.setAttribute('aria-label', b.title);
  b.firstElementChild.firstElementChild.setAttribute('d', on ?
    'M9 3v6H3m18 0h-6V3M3 15h6v6m6 0v-6h6' :
    'M3 9V3h6m6 0h6v6m0 6v6h-6m-6 0H3v-6');
  document.querySelector('.directory').inert = on;
  document.querySelector('header').inert = on;
  b.focus({ preventScroll: true });
}

const tiles = cast.map((item, n) => {
  const b = document.createElement('button');
  b.type = 'button';
  b.title = item[1];
  b.setAttribute('aria-label', item[1] + ', ' + item[2]);
  b.style.setProperty('--x', ((n % 7) * 100 / 6) + '%');
  b.style.setProperty('--y', (Math.floor(n / 7) * 100 / 3) + '%');
  b.onclick = () => {
    select(n);
    if (matchMedia('(max-width: 840px)').matches) byId('screen').scrollIntoView({block: 'start'});
  };
  b.onmouseenter = b.onfocus = () => describe(n);
  b.onmouseleave = b.onblur = () => describe(current);
  byId('roster').append(b);
  return b;
});

const tabs = modes.map(mode => {
  const b = document.createElement('button');
  b.type = 'button';
  const count = cast.filter((_, n) => mode === 'All' || group(n) === mode).length;
  b.innerHTML = mode + '<span>' + count + '</span>';
  b.onclick = () => filter(mode);
  byId('filters').append(b);
  return b;
});
byId('motion').onclick = () => { plate = false; select(current); };
byId('plate').onclick = () => { plate = true; angle = -1; select(current); };
byId('next').onclick = () => step(1);
byId('back').onclick = () => step(-1);
byId('expand').onclick = () => enlarge(!document.body.classList.contains('enlarged'));
addEventListener('keydown', e => {
  if (e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return;
  if (!byId('angles').hidden && /^[1-4]$/.test(e.key)) {
    focusAngle(Number(e.key) - 1);
    angles[angle].focus({preventScroll: true});
    return;
  }
  if (e.key === 'Escape') {
    if (plate && angle >= 0) focusAngle(-1);
    else if (document.body.classList.contains('enlarged')) enlarge(false);
  }
  if (!['ArrowLeft', 'ArrowRight'].includes(e.key)) return;
  e.preventDefault();
  step(e.key === 'ArrowRight' ? 1 : -1);
  if (tiles.includes(document.activeElement)) tiles[current].focus({preventScroll: true});
});
addEventListener('hashchange', () => {
  if (deepLink() < 0 || current === deepLink()) return;
  current = deepLink();
  filter('All');
});
filter('All');

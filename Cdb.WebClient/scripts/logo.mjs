// Rysuje logo: pika z samych prostych. Uruchomienie: `npm run logo`.
//
// Głowę wypełnia siatka: prosta łączy i-ty punkt obrysu z (shift - i)-tym, a przesunięcia idą parami (+, -), więc rysunek
// jest dokładnie symetryczny. Nóżkę wypełniają proste, których jeden koniec schodzi po osi, a drugi obiega stopkę - jej
// wklęsłe boki są ich obwiednią. Krótkie cięciwy wzdłuż obrysu zagęszczają linie ku krawędzi i zamykają kontur.
import { writeFileSync } from 'node:fs';

const NOTCH = 3.5;
const SOFTNESS = 0.04;
const STEM = { raise: 0.4, foot: 0.4, toe: 0.035, turn: 2.6, bottom: -1.04, density: 0.17 };
const SHIFTS = [0.117, 0.333];
const EDGE = [0.02, 0.04, 0.07, 0.11];
const BOX = 128;
const COLORS = ['#ff6b6b', '#e0609f', '#8f6bf0', '#5b8def'];
const MOBILE_COLORS = ['#efead8', '#d0c9c0', '#6d8b74', '#5f7161'];
const COLOR_ANGLE = 0.6;

const round = (value) => String(Math.round(value * 10) / 10);
const distance = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
const between = (a, b, part) => [a[0] + (b[0] - a[0]) * part, a[1] + (b[1] - a[1]) * part];

/** Odwrócone serce; `NOTCH` wypłyca wcięcie, w którym staje nóżka. */
function head(t) {
  const x = 16 * Math.sin(t) ** 3;
  const y = 13 * Math.cos(t) - 5 * Math.cos(2 * t) - 2 * Math.cos(3 * t) - Math.cos(4 * t);
  const fill = y > 0 ? NOTCH * Math.exp(-((x / 5) ** 2)) : 0;
  return [x / 17, -(y + fill) / 17];
}

/** Zamknięta łamana podzielona na `count` równych odcinków. */
function divide(points, count) {
  const closed = [...points, points[0]];
  const lengths = [0];
  for (let i = 1; i < closed.length; i++) {
    lengths.push(lengths[i - 1] + distance(closed[i - 1], closed[i]));
  }
  let at = 0;
  return Array.from({ length: count }, (_, i) => {
    const target = (lengths.at(-1) * i) / count;
    while (lengths[at + 1] < target) {
      at++;
    }
    return between(closed[at], closed[at + 1], (target - lengths[at]) / (lengths[at + 1] - lengths[at]));
  });
}

/** Każdy punkt staje się średnią sąsiadów, co zaokrągla czubek i wcięcie, a łagodne łuki zostawia. */
function soften(points) {
  const reach = Math.round(points.length * SOFTNESS);
  return points.map((_, i) => {
    const near = Array.from({ length: 2 * reach + 1 }, (_, k) => points[(i + k - reach + points.length) % points.length]);
    return [0, 1].map((axis) => near.reduce((sum, point) => sum + point[axis], 0) / near.length);
  });
}

const raw = Array.from({ length: 4000 }, (_, i) => head((2 * Math.PI * i) / 4000));
const smooth = soften(soften(divide(raw, 1200)));
const outline = (count) => divide(smooth, count);
const border = outline(400);

function isInside([x, y]) {
  let inside = false;
  border.forEach(([x1, y1], i) => {
    const [x2, y2] = border[(i + 1) % border.length];
    if (y1 > y !== y2 > y && x < ((x2 - x1) * (y - y1)) / (y2 - y1) + x1) {
      inside = !inside;
    }
  });
  return inside;
}

/** Prosta przerzucona nad wcięciem wychodzi poza głowę i zalałaby je, więc odpada. */
function staysInside(a, b) {
  return Array.from({ length: 19 }, (_, i) => between(a, b, (i + 1) / 20)).every(isInside);
}

function mesh(count) {
  const points = outline(count);
  const lines = [];
  for (const shift of SHIFTS.flatMap((part) => [Math.round(part * count), -Math.round(part * count)])) {
    for (let i = 0; i < count; i++) {
      const j = (shift - i + 2 * count) % count;
      if (j - i > 1 && i + count - j > 1 && staysInside(points[i], points[j])) {
        lines.push([points[i], points[j]]);
      }
    }
  }
  return lines;
}

function headEdge(count) {
  const points = outline(count);
  const steps = [...new Set([1, ...EDGE.map((part) => Math.round(part * count))])];
  return steps.flatMap((step) => points.map((point, i) => [point, points[(i + step) % count]]));
}

/** Prawa połowa stopki: od osi po podstawie i dookoła zaokrąglonego palca. */
function footPoint(part) {
  const flat = STEM.foot - STEM.toe;
  const along = part * (flat + STEM.turn * STEM.toe);
  if (along <= flat) {
    return [along, STEM.bottom];
  }
  const angle = (along - flat) / STEM.toe;
  return [flat + STEM.toe * Math.sin(angle), STEM.bottom + STEM.toe * (1 - Math.cos(angle))];
}

function stem(count) {
  const top = smooth[0][1] + STEM.raise;
  const foot = Array.from({ length: count + 1 }, (_, i) => footPoint(i / count));
  // Ostatnia prosta jest styczna do palca, więc bok nóżki przechodzi w niego bez załamania.
  const end = foot[count][1] - foot[count][0] * Math.tan(STEM.turn);
  const strings = foot.map((point, i) => [[0, top + ((end - top) * i) / count], point]);
  const edge = [1, 3].flatMap((step) => foot.slice(step).map((point, i) => [foot[i], point]));
  return [...strings, ...edge].flatMap((line) => [line, line.map(([x, y]) => [-x, y])]);
}

function drawSpade(count, width) {
  const lines = [...mesh(count), ...headEdge(count), ...stem(Math.round(count * STEM.density))];
  const xs = lines.flat().map(([x]) => x);
  const ys = lines.flat().map(([, y]) => y);
  const [left, right, top, bottom] = [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
  const scale = (BOX - width - 2) / Math.max(right - left, bottom - top);
  const place = ([x, y]) => [BOX / 2 + (x - (left + right) / 2) * scale, BOX / 2 - (y - (top + bottom) / 2) * scale];
  const placed = lines.map((line) => line.map(place));

  const [cos, sin] = [Math.cos(COLOR_ANGLE), Math.sin(COLOR_ANGLE)];
  const along = placed.flat().map(([x, y]) => (x - BOX / 2) * cos + (y - BOX / 2) * sin);
  const end = (reach) => [BOX / 2 + reach * cos, BOX / 2 + reach * sin].map(round);
  return {
    width,
    path: placed.map(([a, b]) => `M${a.map(round).join(' ')}L${b.map(round).join(' ')}`).join(''),
    from: end(Math.min(...along) + 14),
    to: end(Math.max(...along) - 14),
    radius: Math.max(...placed.flat().map((point) => distance(point, [BOX / 2, BOX / 2]))) + width / 2,
  };
}

function toSvg({ width, path, from, to }, colors) {
  const stops = colors.map((color, i) => `<stop offset="${round((100 * i) / (colors.length - 1))}%" stop-color="${color}"/>`);
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${BOX} ${BOX}">
  <!-- Rysuje to scripts/logo.mjs. -->
  <defs>
    <linearGradient id="logo" gradientUnits="userSpaceOnUse" x1="${from[0]}" y1="${from[1]}" x2="${to[0]}" y2="${to[1]}">
      ${stops.join('\n      ')}
    </linearGradient>
  </defs>
  <path fill="none" stroke="url(#logo)" stroke-width="${width}" stroke-linecap="round" d="${path}"/>
</svg>
`;
}

/** Pierwszy plan ikony na Androidzie: 108 dp, z czego żaden kształt ikony nie przycina środkowych 66. */
function toAndroidVector({ width, path, from, to, radius }, colors) {
  const scale = 32.5 / radius;
  const offset = 54 - (BOX / 2) * scale;
  const items = colors.map((color, i) => `<item android:color="${color.toUpperCase()}" android:offset="${(i / (colors.length - 1)).toFixed(2)}" />`);
  return `<?xml version="1.0" encoding="utf-8"?>
<!-- Rysuje to Cdb.WebClient/scripts/logo.mjs. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:aapt="http://schemas.android.com/aapt"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <group
        android:scaleX="${scale.toFixed(4)}"
        android:scaleY="${scale.toFixed(4)}"
        android:translateX="${offset.toFixed(2)}"
        android:translateY="${offset.toFixed(2)}">
        <path
            android:pathData="${path}"
            android:strokeLineCap="round"
            android:strokeWidth="${width}">
            <aapt:attr name="android:strokeColor">
                <gradient
                    android:endX="${to[0]}"
                    android:endY="${to[1]}"
                    android:startX="${from[0]}"
                    android:startY="${from[1]}"
                    android:type="linear">
                    ${items.join('\n                    ')}
                </gradient>
            </aapt:attr>
        </path>
    </group>
</vector>
`;
}

const save = (path, text) => writeFileSync(new URL(`../../${path}`, import.meta.url), text.replaceAll('\n', '\r\n'));

// Im mniejszy rozmiar, tym mniej linii i tym grubsze, bo cienkie na kilkunastu pikselach znikają.
const logo = drawSpade(56, 1);
save('Cdb.WebClient/public/images/logo.svg', toSvg(logo, COLORS));
save('Cdb.WebClient/public/images/logo-small.svg', toSvg(drawSpade(36, 1.8), COLORS));
save('Cdb.WebClient/public/images/logo-large.svg', toSvg(drawSpade(110, 0.4), COLORS));
save('Cdb.Mobile/assets/images/logo.svg', toSvg(logo, MOBILE_COLORS));
save('Cdb.Mobile/android/app/src/main/res/drawable/ic_launcher_foreground.xml', toAndroidVector(logo, MOBILE_COLORS));

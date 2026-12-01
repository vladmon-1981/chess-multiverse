#!/usr/bin/env node
/* Тексты и реплики диктора веб-версии для Apple TV (ios/ChessMultiverse3D/tvOS/Resources/):
 *   themes.json     — русские тексты вселенных из js/themes.js;
 *   themes_en.json  — то же на английском (js/i18n-en.js накладывается так же, как в браузере);
 *   strings_en.json — словарь интерфейса веба «русский текст → английский» (I18N.en), tvOS берёт из него общие надписи.
 * Функции-шаблоны превращаются в строки с метками: (c) => `${c.side} ...` → "{side} ...", (name) => `${name}` → "{0}".
 * Имена персонажей — из js/three/<тема>.js (const NAMES). Запуск: node tools/gen_tv_themes.js */
const fs = require('fs');
const path = require('path');
const vm = require('vm');
const root = path.resolve(__dirname, '..');
const read = (f) => fs.readFileSync(path.join(root, f), 'utf8');
const KEYS = ['cars', 'hospital', 'hockey', 'magic'];

function load(lang) {
    const win = { CM: { Themes3D: {} } };
    for (const key of KEYS) {
        const m = read('js/three/' + key + '.js').match(/const NAMES = (\{[\s\S]*?\n    \});/);
        if (!m) throw new Error('NAMES не найдены в ' + key);
        win.CM.Themes3D[key] = { names: vm.runInNewContext('(' + m[1] + ')') };
    }
    const merge = (target, src) => {
        for (const k of Object.keys(src)) {
            const v = src[k];
            if (v && typeof v === 'object' && !Array.isArray(v) && target[k] && typeof target[k] === 'object') merge(target[k], v);
            else target[k] = v;
        }
        return target;
    };
    win.I18N = { lang, en: {}, themes: {}, merge };
    win.window = win;
    win.tr = (s) => (lang === 'en' && win.I18N.en[s] !== undefined ? win.I18N.en[s] : s);
    const ctx = vm.createContext(win);
    if (lang === 'en') vm.runInContext(read('js/i18n-en.js'), ctx);
    vm.runInContext(read('js/themes.js'), ctx);
    return win;
}

const proxy = new Proxy({}, { get: (_, p) => (p === Symbol.toPrimitive ? () => '{0}' : typeof p === 'string' ? '{' + p + '}' : undefined) });
const conv = (v) => {
    if (typeof v === 'function') return v(proxy);
    if (Array.isArray(v)) return v.map(conv);
    if (v && typeof v === 'object') return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, conv(x)]));
    return v;
};

const dir = path.join(root, 'ios/ChessMultiverse3D/tvOS/Resources');
fs.mkdirSync(dir, { recursive: true });
for (const lang of ['ru', 'en']) {
    const win = load(lang);
    const out = {};
    for (const [key, T] of Object.entries(win.THEMES)) {
        out[key] = { name: T.name, tagline: T.tagline, sides: T.sides, pieceNames: T.pieceNames, texts: conv(T.texts), voice: conv(T.voice) };
    }
    const dest = path.join(dir, lang === 'ru' ? 'themes.json' : 'themes_en.json');
    fs.writeFileSync(dest, JSON.stringify(out, null, 1));
    console.log('ok', path.basename(dest), Object.keys(out).join(','), fs.statSync(dest).size, 'байт');
    if (lang === 'en') {
        const sdest = path.join(dir, 'strings_en.json');
        fs.writeFileSync(sdest, JSON.stringify(win.I18N.en, null, 1));
        console.log('ok', path.basename(sdest), Object.keys(win.I18N.en).length, 'строк');
    }
}

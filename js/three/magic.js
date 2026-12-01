/*
 * Тема «Маги и чародеи»: волшебные шахматы, высеченные из камня — Орден Рассвета (светлый известняк)
 * против Круга Полуночи (чёрный сланец). Стиль — «живые каменные шахматы» из сказок о волшебниках:
 * воины в глухих шлемах, король с мечом, всадник с копьём; фигуры скользят по полу, а битые разлетаются на камни.
 * Свой дизайн: точные копии чужих фигур, названия и символы не используем.
 * Король с мечом и бородой, королева в короне со скипетром, башня со стрельчатыми окнами, волшебник
 * в остроконечном капюшоне с посохом-крюком, всадник на коне в броне, пешки — воины со щитом и копьём.
 * Первый образец — картинка владельца (docs/magic-reference.png).
 */
(function () {
    'use strict';
    const CM = window.CM;
    const T = THREE;
    const { profile, lathe, deform, extrude, taperedTube, tube } = CM.G;
    const { mesh } = CM;

    // Текстура тёсаного камня (серая — тон задаёт цвет материала): пятна, вкрапления, тонкие трещинки
    let stoneTex = null, stoneBump = null;
    function stoneMaps() {
        if (stoneTex) return;
        const draw = (ctx, w, h) => {
            const rnd = CM.Tex.rng(404);
            ctx.fillStyle = '#d6d6d6';
            ctx.fillRect(0, 0, w, h);
            for (let i = 0; i < 90; i++) {
                const r = 10 + rnd() * 60;
                ctx.fillStyle = rnd() < 0.5 ? 'rgba(0,0,0,' + (0.03 + rnd() * 0.06) + ')' : 'rgba(255,255,255,' + (0.03 + rnd() * 0.07) + ')';
                ctx.beginPath(); ctx.arc(rnd() * w, rnd() * h, r, 0, Math.PI * 2); ctx.fill();
            }
            for (let i = 0; i < 9000; i++) {
                const v = Math.floor(120 + rnd() * 135);
                ctx.fillStyle = 'rgba(' + v + ',' + v + ',' + v + ',0.35)';
                ctx.fillRect(rnd() * w, rnd() * h, 1 + rnd() * 2, 1 + rnd() * 2);
            }
            ctx.strokeStyle = 'rgba(40,40,40,0.35)';
            for (let i = 0; i < 14; i++) {
                ctx.lineWidth = 0.6 + rnd() * 1.2;
                let x = rnd() * w, y = rnd() * h;
                ctx.beginPath(); ctx.moveTo(x, y);
                for (let k = 0; k < 6; k++) { x += (rnd() - 0.5) * 50; y += (rnd() - 0.5) * 50; ctx.lineTo(x, y); }
                ctx.stroke();
            }
        };
        stoneTex = CM.Tex.canvas(512, 512, draw, { repeat: true });
        stoneBump = CM.Tex.canvas(512, 512, draw, { repeat: true, linear: true });
        stoneTex.repeat.set(2, 2);
        stoneBump.repeat.set(2, 2);
    }

    /** Фигуры высечены из камня: светлые — из известняка, тёмные — из чёрного сланца. Без лака и свечения. */
    function materials(color) {
        stoneMaps();
        const w = color === 'w';
        const stone = (tone, rough = 0.82, extra = {}) => new T.MeshStandardMaterial(Object.assign({
            color: tone, map: stoneTex, bumpMap: stoneBump, bumpScale: 1.4, roughness: rough, metalness: 0
        }, extra));
        const body = stone(w ? '#efe9dc' : '#4b4744');
        return {
            body,
            cloth: stone(w ? '#e6dfd0' : '#433f3c', 0.86, { side: T.DoubleSide }),
            skin: body,
            // Резные пояски и детали — тот же камень чуть другого тона
            gold: stone(w ? '#cfc4ae' : '#5f5a54', 0.7),
            dark: new T.MeshStandardMaterial({ color: w ? '#5e564b' : '#121110', roughness: 0.8 }),
            orb: stone(w ? '#f4efe4' : '#57524d', 0.55),
            window: new T.MeshStandardMaterial({ color: '#191715', roughness: 0.9 }),
            eye: new T.MeshStandardMaterial({ color: w ? '#4a443b' : '#0e0d0c', roughness: 0.8 })
        };
    }
    const MATS = { w: materials('w'), b: materials('b') };

    // ---------- Подставка: широкий резной диск с двумя каменными поясками и звёздочками ----------
    const BASE_TOP = 0.118;
    function base(m, r = 0.3) {
        const g = new T.Group();
        const pts = profile([
            ['M', 0, 0], ['L', r, 0],
            ['Q', r + 0.014, 0.004, r + 0.012, 0.03],
            ['L', r + 0.006, 0.056],
            ['Q', r - 0.004, 0.07, r - 0.032, 0.073],
            ['L', r - 0.052, 0.086],
            ['Q', r - 0.042, 0.102, r - 0.064, 0.11],
            ['L', r - 0.09, BASE_TOP], ['L', 0, BASE_TOP]
        ], 6);
        g.add(mesh(lathe(pts, 56), m.body));
        const ring1 = new T.TorusGeometry(r + 0.009, 0.011, 8, 64);
        g.add(mesh(ring1, m.gold, 0, 0.044, 0, { rx: Math.PI / 2 }));
        const ring2 = new T.TorusGeometry(r - 0.07, 0.008, 8, 56);
        g.add(mesh(ring2, m.gold, 0, 0.11, 0, { rx: Math.PI / 2 }));
        // Звёздочки-ромбы по кромке, как на резных подставках образца
        const star = new T.OctahedronGeometry(0.02, 0);
        for (let i = 0; i < 8; i++) {
            const a = (i / 8) * Math.PI * 2 + Math.PI / 8;
            g.add(mesh(star, m.gold, Math.sin(a) * (r - 0.03), 0.077, Math.cos(a) * (r - 0.03), { ry: a, s: [1, 1.5, 0.45], rx: -0.5 }));
        }
        return g;
    }

    // Складки ткани: радиус «гуляет» по кругу, сильнее книзу
    function folds(geo, yTop, yBottom, n = 9, amp = 0.06) {
        return deform(geo, (v) => {
            const t = Math.min(1, Math.max(0, (yTop - v.y) / (yTop - yBottom)));
            const a = Math.atan2(v.x, v.z);
            const k = 1 + amp * t * Math.sin(a * n + 0.6);
            v.x *= k; v.z *= k;
        });
    }

    /**
     * Персонаж в мантии. o: { sh — высота плеч, R — радиус подола, crown: 'king'|'queen',
     * hood, staff, beard, cape, hair, hands: 'staff'|'clasp' }
     */
    function mage(m, o) {
        const g = new T.Group();
        g.add(base(m, o.baseR || 0.3));
        const y0 = BASE_TOP - 0.006;
        const sh = o.sh, R = o.R || 0.2;
        const waistY = y0 + (sh - y0) * 0.56, waistR = o.waistR || 0.1, shR = o.shR || 0.122, neckR = 0.04;
        const robePts = profile([
            ['M', 0, y0], ['L', R, y0],
            ['C', R * 0.96, y0 + 0.16, waistR * 1.25, waistY - 0.12, waistR, waistY],
            ['C', waistR * 0.96, waistY + 0.06, shR, sh - 0.07, shR, sh],
            ['Q', shR * 0.92, sh + 0.045, neckR, sh + 0.05],
            ['L', neckR, sh + 0.075], ['L', 0, sh + 0.075]
        ], 12);
        const robe = folds(lathe(robePts, 64), waistY, y0, 9, 0.07);
        g.add(mesh(robe, m.body));
        // Золотая кайма подола, пояс и полоса по переду мантии
        g.add(mesh(new T.TorusGeometry(R * 1.02, 0.011, 8, 64), m.gold, 0, y0 + 0.012, 0, { rx: Math.PI / 2 }));
        g.add(mesh(new T.TorusGeometry(waistR + 0.006, 0.011, 8, 48), m.gold, 0, waistY, 0, { rx: Math.PI / 2 }));
        const front = [];
        for (let i = 0; i < robePts.length; i += 3) {
            const p = robePts[i];
            if (p.y < y0 + 0.02 || p.y > sh) continue;
            // Складка на переду (угол 0) — та же формула, что в folds()
            const t = Math.min(1, Math.max(0, (waistY - p.y) / (waistY - y0)));
            const k = 1 + 0.07 * t * Math.sin(0.6);
            front.push([0, p.y, p.x * k + 0.006]);
        }
        if (front.length > 2) g.add(mesh(tube(front, 0.009, 40, 6), m.gold));
        // Пряжка-звезда на поясе
        g.add(mesh(new T.OctahedronGeometry(0.024, 0), m.gold, 0, waistY, waistR + 0.02, { s: [1, 1.3, 0.5] }));

        // Голова
        const headY = sh + 0.075 + 0.062;
        const headR = o.headR || 0.07;
        g.add(mesh(new T.SphereGeometry(headR, 28, 20), m.skin, 0, headY, 0, { s: [0.95, 1.08, 1] }));
        // Нос и тень глаз — чтобы лицо читалось издалека
        g.add(mesh(new T.ConeGeometry(0.013, 0.035, 10), m.skin, 0, headY - 0.006, headR * 0.98, { rx: Math.PI / 2 - 0.25 }));
        for (const s of [-1, 1]) g.add(mesh(new T.SphereGeometry(0.011, 10, 8), m.dark, s * 0.026, headY + 0.014, headR * 0.86, { s: [1.2, 0.6, 0.5] }));

        // Рукава-раструбы и кисти
        const handY = waistY + 0.05;
        for (const s of [-1, 1]) {
            const holdStaff = o.staff && s === 1;
            const end = holdStaff ? [0.135, handY + 0.05, 0.1]
                : o.sword ? [s * 0.024, handY + 0.03, 0.135] : [s * 0.045, handY, 0.105];
            const sleeve = taperedTube([
                [s * (shR - 0.01), sh - 0.015, 0],
                [s * (shR + 0.02), sh - 0.11, 0.03],
                [end[0] + s * 0.01, end[1] + 0.02, end[2] - 0.03]
            ], (t) => 0.034 + t * t * 0.03, 24, 14);
            g.add(mesh(sleeve, m.body));
            g.add(mesh(new T.SphereGeometry(0.027, 14, 10), m.skin, end[0], end[1], end[2] + 0.005));
        }

        if (o.sword) {
            // Двуручный меч остриём вниз, ладони на рукояти
            const hilt = new T.Vector3(0, handY + 0.03, 0.15);
            const tip = new T.Vector3(0, y0 + 0.02, R + 0.03);
            const dir = new T.Vector3().subVectors(hilt, tip);
            const len = dir.length();
            const sword = new T.Group();
            sword.add(mesh(new T.BoxGeometry(0.036, len - 0.1, 0.011), m.gold, 0, (len - 0.1) / 2 + 0.04, 0));
            const tipGeo = new T.ConeGeometry(0.025, 0.05, 4);
            tipGeo.rotateX(Math.PI);
            sword.add(mesh(tipGeo, m.gold, 0, 0.02, 0, { s: [1, 1, 0.3], ry: Math.PI / 4 }));
            sword.add(mesh(new T.BoxGeometry(0.19, 0.022, 0.03), m.gold, 0, len - 0.06, 0));
            sword.add(mesh(new T.CylinderGeometry(0.014, 0.014, 0.09, 10), m.dark, 0, len - 0.005, 0));
            sword.add(mesh(new T.SphereGeometry(0.024, 12, 10), m.gold, 0, len + 0.045, 0));
            sword.position.copy(tip);
            sword.rotation.x = Math.atan2(dir.z, dir.y);
            g.add(sword);
        }

        if (o.orbInHands) {
            // Светящаяся сфера в сложенных ладонях
            g.add(mesh(new T.SphereGeometry(0.042, 22, 16), m.orb, 0, handY + 0.045, 0.125));
            g.add(mesh(new T.TorusGeometry(0.044, 0.005, 6, 28), m.gold, 0, handY + 0.045, 0.125, { rx: Math.PI / 2 }));
        }

        if (o.collar) {
            // Широкий воротник-пелерина с золотой каймой
            const colPts = profile([
                ['M', neckR + 0.012, sh + 0.06],
                ['Q', shR + 0.02, sh + 0.035, shR + 0.045, sh - 0.06]
            ], 10);
            g.add(mesh(folds(lathe(colPts, 48), sh + 0.05, sh - 0.06, 10, 0.08), m.cloth));
            g.add(mesh(new T.TorusGeometry(shR + 0.046, 0.009, 6, 48), m.gold, 0, sh - 0.058, 0, { rx: Math.PI / 2 }));
        }

        if (o.staff) {
            // Посох со сферой в золотой оправе
            const top = headY + (o.staffTop || 0.12);
            const sx = 0.15, sz = 0.105;
            g.add(mesh(new T.CylinderGeometry(0.011, 0.014, top - y0, 12), m.gold, sx, (top + y0) / 2, sz));
            if (o.crozier) {
                // Посох с загнутым верхом
                g.add(mesh(new T.TorusGeometry(0.045, 0.012, 8, 24, Math.PI * 1.3), m.gold, sx, top + 0.045, sz - 0.0, { ry: Math.PI / 2, rz: -0.15 }));
                g.add(mesh(new T.SphereGeometry(0.018, 10, 8), m.gold, sx, top + 0.003, sz));
            } else {
                // Скипетр-набалдашник с короткими зубцами
                g.add(mesh(new T.SphereGeometry(0.036, 18, 14), m.orb, sx, top + 0.04, sz));
                for (let i = 0; i < 4; i++) {
                    const a = i * Math.PI / 2;
                    g.add(mesh(new T.ConeGeometry(0.011, 0.04, 6), m.gold, sx + Math.sin(a) * 0.03, top + 0.075, sz + Math.cos(a) * 0.03));
                }
                g.add(mesh(new T.CylinderGeometry(0.02, 0.012, 0.03, 12), m.gold, sx, top + 0.005, sz));
            }
        }

        if (o.hood) {
            // Остроконечный капюшон, открытый спереди (лицо видно)
            const tip = headY + (o.hoodTip || 0.17);
            const hoodPts = profile([
                ['M', shR * 0.92, sh + 0.01],
                ['Q', headR + 0.05, headY - 0.03, headR + 0.025, headY + 0.02],
                ['Q', headR * 0.55, tip - 0.05, 0.0, tip]
            ], 14);
            const hood = lathe(hoodPts, 40, 0.85, Math.PI * 2 - 1.7);
            g.add(mesh(hood, m.cloth));
        }

        if (o.hair) {
            // Длинные волосы за спиной
            const hairPts = profile([
                ['M', 0.0, headY + headR + 0.005],
                ['Q', headR + 0.02, headY + headR * 0.6, headR + 0.016, headY - 0.02],
                ['Q', headR + 0.03, sh + 0.02, shR - 0.005, sh - 0.12]
            ], 12);
            g.add(mesh(lathe(hairPts, 32, Math.PI * 0.6, Math.PI * 0.8), m.cloth));
        }

        if (o.cape) {
            // Плащ со стоячим воротником — только сзади
            const capePts = profile([
                ['M', neckR + 0.03, sh + 0.11],
                ['Q', shR + 0.01, sh + 0.06, shR + 0.022, sh - 0.01],
                ['C', shR + 0.05, waistY, R + 0.01, y0 + 0.12, R + 0.035, y0 + 0.005]
            ], 14);
            const cape = folds(lathe(capePts, 48, Math.PI * 0.62, Math.PI * 0.76), sh, y0, 11, 0.09);
            g.add(mesh(cape, m.cloth));
        }

        if (o.beard) {
            // Длинная борода клином до груди
            const beard = new T.ConeGeometry(0.058, 0.2, 18);
            beard.rotateX(Math.PI);
            g.add(mesh(beard, m.skin, 0, headY - 0.105, headR * 0.72, { rx: -0.18, s: [1, 1, 0.55] }));
        }

        if (o.crown) crown(g, m, headY + headR * 0.82, o.crown === 'king' ? 5 : 7, o.crown === 'king' ? 0.075 : 0.06, o.crown === 'king' ? 0.06 : 0.095);
        return g;
    }

    // Корона: обруч и зубцы с шариками; самый высокий зубец — спереди
    function crown(g, m, y, n, r, h) {
        g.add(mesh(new T.CylinderGeometry(r, r * 0.92, 0.032, 28, 1, true), m.gold, 0, y, 0));
        g.add(mesh(new T.TorusGeometry(r, 0.006, 6, 28), m.gold, 0, y - 0.016, 0, { rx: Math.PI / 2 }));
        const spike = new T.ConeGeometry(0.016, h, 4);
        const ball = new T.SphereGeometry(0.012, 10, 8);
        for (let i = 0; i < n; i++) {
            const a = (i / n) * Math.PI * 2;
            const k = i === 0 ? 1.35 : 1;
            const x = Math.sin(a) * r, z = Math.cos(a) * r;
            g.add(mesh(spike, m.gold, x, y + 0.016 + h * k / 2, z, { s: [1, k, 1], ry: a }));
            g.add(mesh(ball, m.gold, x, y + 0.016 + h * k + 0.008, z));
        }
        // Камень во лбу короны
        g.add(mesh(new T.OctahedronGeometry(0.016, 0), m.orb, 0, y, r + 0.008, { s: [1, 1.3, 0.6] }));
    }

    // ---------- Воин (пешка): глухой шлем, щит-капля, копьё ----------
    function soldier(m) {
        const g = new T.Group();
        g.add(base(m, 0.26));
        const y0 = BASE_TOP - 0.006;
        const top = y0 + 0.26;
        const bodyPts = profile([
            ['M', 0, y0], ['L', 0.16, y0],
            ['C', 0.15, y0 + 0.08, 0.1, y0 + 0.13, 0.095, y0 + 0.2],
            ['Q', 0.1, y0 + 0.245, 0.055, top], ['L', 0, top]
        ], 12);
        g.add(mesh(folds(lathe(bodyPts, 48), y0 + 0.13, y0, 8, 0.07), m.body));
        g.add(mesh(new T.TorusGeometry(0.1, 0.011, 6, 36), m.gold, 0, y0 + 0.13, 0, { rx: Math.PI / 2 }));
        // Наплечники
        for (const sd of [-1, 1]) g.add(mesh(CM.G.ellipsoid(0.05, 0.03, 0.055, 14, 10), m.gold, sd * 0.085, top - 0.03, 0));
        // Глухой шлем-ведро со смотровой щелью и прорезями
        const hy = top + 0.055;
        g.add(mesh(new T.CylinderGeometry(0.058, 0.064, 0.105, 22), m.body, 0, hy, 0));
        g.add(mesh(new T.CylinderGeometry(0.06, 0.058, 0.014, 22), m.gold, 0, hy + 0.058, 0));
        g.add(mesh(new T.BoxGeometry(0.085, 0.012, 0.012), m.dark, 0, hy + 0.012, 0.06));
        g.add(mesh(new T.BoxGeometry(0.012, 0.05, 0.012), m.gold, 0, hy - 0.012, 0.062));
        // Руки
        const handL = [-0.1, y0 + 0.15, 0.09], handR = [0.11, y0 + 0.16, 0.07];
        for (const [sd, hd] of [[-1, handL], [1, handR]]) {
            g.add(mesh(taperedTube([[sd * 0.08, top - 0.03, 0], [sd * 0.115, top - 0.08, 0.03], [hd[0], hd[1], hd[2] - 0.02]], (t) => 0.026 - t * 0.006, 14, 8), m.body));
            g.add(mesh(new T.SphereGeometry(0.022, 12, 8), m.body, hd[0], hd[1], hd[2]));
        }
        // Щит в левой руке
        const sh = new T.Shape();
        sh.moveTo(-0.07, 0.08); sh.lineTo(0.07, 0.08);
        sh.quadraticCurveTo(0.075, -0.03, 0, -0.12);
        sh.quadraticCurveTo(-0.075, -0.03, -0.07, 0.08);
        g.add(mesh(extrude(sh, 0.016, 0.006, 2, 12), m.gold, -0.12, y0 + 0.15, 0.115, { ry: -0.45 }));
        g.add(mesh(new T.SphereGeometry(0.018, 10, 8), m.body, -0.112, y0 + 0.165, 0.135, { s: [1, 1, 0.6] }));
        // Копьё в правой
        const spearTop = y0 + 0.47;
        g.add(mesh(new T.CylinderGeometry(0.008, 0.009, spearTop - y0, 8), m.gold, handR[0], (spearTop + y0) / 2, handR[2]));
        g.add(mesh(new T.ConeGeometry(0.018, 0.06, 4), m.gold, handR[0], spearTop + 0.03, handR[2], { s: [1, 1, 0.4] }));
        return g;
    }

    // ---------- Башня мага (ладья): восьмигранная, со стрельчатыми окнами и шпилями ----------
    function tower(m) {
        const g = new T.Group();
        g.add(base(m, 0.3));
        const y0 = BASE_TOP - 0.006;
        const ph0 = -Math.PI / 8;   // грани восьмигранника смотрят ровно вперёд, вбок и назад
        const bodyPts = profile([
            ['M', 0, y0], ['L', 0.215, y0], ['L', 0.215, y0 + 0.05],
            ['L', 0.19, y0 + 0.07], ['L', 0.172, y0 + 0.5],
            ['L', 0.205, y0 + 0.54], ['L', 0.214, y0 + 0.6], ['L', 0, y0 + 0.6]
        ], 2);
        g.add(mesh(lathe(bodyPts, 8, ph0), m.body));
        const band = (y, r, h) => g.add(mesh(new T.CylinderGeometry(r, r, h, 8, 1, false, ph0), m.gold, 0, y, 0));
        band(y0 + 0.06, 0.2, 0.018);
        band(y0 + 0.27, 0.183, 0.014);
        band(y0 + 0.535, 0.2, 0.016);
        // Зубцы
        const merlon = CM.G.roundedBox(0.075, 0.07, 0.045, 0.008, 2);
        const fc = Math.cos(Math.PI / 8);
        for (let i = 0; i < 8; i++) {
            const a = (i / 8) * Math.PI * 2;
            g.add(mesh(merlon, m.body, Math.sin(a) * 0.19 * fc, y0 + 0.635, Math.cos(a) * 0.19 * fc, { ry: a }));
        }
        // Центральный шпиль и малые шпили
        const spireY = y0 + 0.6;
        g.add(mesh(new T.CylinderGeometry(0.095, 0.105, 0.09, 8, 1, false, ph0), m.body, 0, spireY + 0.045, 0));
        g.add(mesh(new T.ConeGeometry(0.11, 0.16, 8, 1, false, ph0), m.body, 0, spireY + 0.17, 0));
        g.add(mesh(new T.SphereGeometry(0.018, 10, 8), m.gold, 0, spireY + 0.26, 0));
        g.add(mesh(new T.ConeGeometry(0.006, 0.05, 6), m.gold, 0, spireY + 0.295, 0));
        for (let i = 0; i < 4; i++) {
            const a = (i / 4) * Math.PI * 2 + Math.PI / 4;
            const x = Math.sin(a) * 0.15, z = Math.cos(a) * 0.15;
            g.add(mesh(new T.CylinderGeometry(0.028, 0.03, 0.08, 8), m.body, x, spireY + 0.075, z));
            g.add(mesh(new T.ConeGeometry(0.034, 0.12, 8), m.body, x, spireY + 0.175, z));
            g.add(mesh(new T.SphereGeometry(0.01, 8, 6), m.gold, x, spireY + 0.24, z));
        }
        // Стрельчатые окна на четырёх гранях: нижний ярус — по одному, верхний — сдвоенные
        const win = (a, y, w, h, dx) => {
            const r = (0.172 + (0.19 - 0.172) * (1 - (y - y0 - 0.07) / 0.43)) * fc + 0.004;
            const x = Math.sin(a) * r + Math.cos(a) * dx, z = Math.cos(a) * r - Math.sin(a) * dx;
            g.add(mesh(new T.BoxGeometry(w, h, 0.02), m.window, x, y, z, { ry: a }));
            // Стрельчатый верх — полукруг поверх проёма, чуть впереди грани
            const arch = new T.CircleGeometry(w / 2, 14, 0, Math.PI);
            g.add(mesh(arch, m.window, x + Math.sin(a) * 0.0105, y + h / 2, z + Math.cos(a) * 0.0105, { ry: a, shadow: false }));
            g.add(mesh(new T.BoxGeometry(w + 0.024, 0.012, 0.03), m.gold, x, y - h / 2 - 0.004, z, { ry: a }));
        };
        for (let i = 0; i < 4; i++) {
            const a = (i / 4) * Math.PI * 2;
            win(a, y0 + 0.17, 0.05, 0.09, 0);
            win(a, y0 + 0.39, 0.032, 0.085, -0.025);
            win(a, y0 + 0.39, 0.032, 0.085, 0.025);
        }
        // Дверь спереди
        g.add(mesh(new T.BoxGeometry(0.07, 0.06, 0.02), m.dark, 0, y0 + 0.1, 0.19 * fc + 0.006));
        return g;
    }

    // ---------- Скакун (конь): голова с летящей гривой, золотой налобник ----------
    function headShape() {
        // Морда смотрит в −x (как у классического коня)
        const s = new T.Shape();
        s.moveTo(0.19, 0.1);
        s.bezierCurveTo(0.25, 0.27, 0.235, 0.45, 0.17, 0.59);
        s.bezierCurveTo(0.14, 0.67, 0.105, 0.72, 0.075, 0.76);
        s.lineTo(0.095, 0.86);
        s.bezierCurveTo(0.055, 0.84, 0.028, 0.81, 0.01, 0.78);
        s.bezierCurveTo(-0.055, 0.77, -0.105, 0.735, -0.15, 0.67);
        s.bezierCurveTo(-0.2, 0.6, -0.255, 0.53, -0.28, 0.47);
        s.bezierCurveTo(-0.298, 0.425, -0.285, 0.39, -0.25, 0.383);
        s.bezierCurveTo(-0.215, 0.376, -0.185, 0.392, -0.145, 0.41);
        s.bezierCurveTo(-0.105, 0.426, -0.078, 0.42, -0.058, 0.4);
        s.bezierCurveTo(-0.1, 0.33, -0.15, 0.24, -0.17, 0.1);
        s.lineTo(0.19, 0.1);
        return s;
    }

    function steed(m) {
        const g = new T.Group();
        g.add(base(m, 0.3));
        const head = new T.Group();
        const geo = extrude(headShape(), 0.1, 0.06, 7, 44);
        deform(geo, (v) => {
            const muzzle = Math.min(1, Math.max(0, (-v.x - 0.05) / 0.22));
            const low = Math.min(1, Math.max(0, (0.34 - v.y) / 0.24));
            v.z *= 1 - 0.36 * muzzle + 0.3 * low;
        });
        head.add(mesh(geo, m.body));
        // Летящая грива: пряди изгибаются назад и в стороны
        const neck = [[0.205, 0.16], [0.235, 0.3], [0.225, 0.42], [0.19, 0.53], [0.15, 0.62], [0.11, 0.7], [0.075, 0.77]];
        neck.forEach(([x, y], i) => {
            for (const side of [-1, 1]) {
                const zz = side * (0.03 + (i % 2) * 0.02);
                const len = 0.07 + (i % 3) * 0.02;
                const strand = taperedTube([
                    [x - 0.035, y + 0.02, zz * 0.4],
                    [x + len * 0.5, y + 0.035, zz * 1.4],
                    [x + len * 0.85, y - 0.03, zz * 2.2],
                    [x + len, y - 0.1, zz * 2.6]
                ], (t) => 0.034 * (1 - t) + 0.004, 20, 8);
                head.add(mesh(strand, m.body));
            }
        });
        // Чёлка на лбу
        head.add(mesh(taperedTube([[0.05, 0.8, 0], [-0.01, 0.79, 0.0], [-0.06, 0.74, 0.03]], (t) => 0.03 * (1 - t) + 0.004, 16, 8), m.body));
        // Глаза (у тёмного скакуна светятся), ноздри
        for (const s of [-1, 1]) {
            head.add(mesh(new T.SphereGeometry(0.025, 14, 10), m.eye, -0.075, 0.68, s * 0.1, { s: [1.1, 0.75, 0.45] }));
            head.add(mesh(new T.SphereGeometry(0.015, 10, 8), m.dark, -0.268, 0.465, s * 0.058, { s: [1, 1, 0.5] }));
        }
        // Золотая уздечка: налобник со звездой, ремни по щекам и вокруг морды
        head.add(mesh(new T.OctahedronGeometry(0.026, 0), m.gold, -0.075, 0.755, 0, { s: [1, 1.3, 0.6], rz: 0.6 }));
        for (const s of [-1, 1]) {
            head.add(mesh(tube([[-0.02, 0.76, s * 0.075], [-0.05, 0.62, s * 0.105], [-0.12, 0.5, s * 0.095], [-0.21, 0.47, s * 0.075]], 0.008, 24, 6), m.gold));
        }
        head.add(mesh(new T.TorusGeometry(0.08, 0.008, 6, 30), m.gold, -0.205, 0.465, 0, { ry: Math.PI / 2, s: [1, 0.85, 1] }));
        // Налобная броня коня — пластина вдоль морды от лба к ноздрям, с гребнем
        const plate = new T.Group();
        plate.add(mesh(CM.G.roundedBox(0.34, 0.022, 0.13, 0.008, 2), m.gold, 0, 0, 0));
        plate.add(mesh(new T.BoxGeometry(0.3, 0.02, 0.014), m.body, 0, 0.016, 0));
        plate.position.set(-0.165, 0.605, 0);
        plate.position.x += -0.84 * 0.03; plate.position.y += 0.55 * 0.03;
        plate.rotation.z = 0.99;
        head.add(plate);
        // Голова с шеей — впереди, морда вперёд (+z)
        head.scale.setScalar(0.7);
        head.position.set(0, 0.075, 0.13);
        head.rotation.y = Math.PI / 2;
        g.add(head);

        // Корпус под попоной: ниспадающая ткань с золотой каймой закрывает ноги до подставки
        const y0 = BASE_TOP - 0.006;
        const capPts = profile([
            ['M', 0, y0], ['L', 0.235, y0],
            ['C', 0.22, y0 + 0.1, 0.16, y0 + 0.2, 0.15, y0 + 0.26],
            ['Q', 0.12, y0 + 0.31, 0, y0 + 0.31]
        ], 12);
        const caparison = folds(lathe(capPts, 56), y0 + 0.2, y0, 12, 0.09);
        caparison.scale(1, 1, 1.22);
        g.add(mesh(caparison, m.cloth, 0, 0, -0.06));
        g.add(mesh(new T.TorusGeometry(0.24, 0.011, 8, 56), m.gold, 0, y0 + 0.014, -0.06, { rx: Math.PI / 2, s: [1, 1.22, 1] }));
        g.add(mesh(new T.TorusGeometry(0.155, 0.009, 8, 48), m.gold, 0, y0 + 0.25, -0.06, { rx: Math.PI / 2, s: [1, 1.22, 1] }));
        // Спина коня и седло
        g.add(mesh(CM.G.ellipsoid(0.13, 0.085, 0.21, 28, 18), m.body, 0, y0 + 0.31, -0.08));
        g.add(mesh(CM.G.ellipsoid(0.115, 0.03, 0.12, 24, 10), m.dark, 0, y0 + 0.385, -0.13));
        g.add(mesh(new T.TorusGeometry(0.1, 0.008, 6, 32), m.gold, 0, y0 + 0.39, -0.13, { rx: Math.PI / 2, s: [1, 1.15, 1] }));
        // Хвост
        g.add(mesh(taperedTube([[0, y0 + 0.33, -0.28], [0, y0 + 0.28, -0.36], [0, y0 + 0.14, -0.38], [0, y0 + 0.04, -0.34]], (t) => 0.035 * (1 - t * 0.7), 20, 8), m.body));

        // Всадник: маг-рыцарь в шлеме с плюмажем, в плаще, с копьём
        const rider = new T.Group();
        const sy = y0 + 0.39;
        const torsoPts = profile([
            ['M', 0, sy], ['L', 0.085, sy],
            ['C', 0.075, sy + 0.08, 0.1, sy + 0.17, 0.098, sy + 0.22],
            ['Q', 0.09, sy + 0.25, 0.035, sy + 0.255], ['L', 0, sy + 0.255]
        ], 10);
        rider.add(mesh(lathe(torsoPts, 36), m.body));
        rider.add(mesh(new T.TorusGeometry(0.083, 0.008, 6, 32), m.gold, 0, sy + 0.08, 0, { rx: Math.PI / 2 }));
        // Ноги по бокам коня, стремена
        for (const sd of [-1, 1]) {
            rider.add(mesh(taperedTube([[sd * 0.06, sy + 0.03, 0.02], [sd * 0.13, sy - 0.02, 0.06], [sd * 0.15, sy - 0.12, 0.03], [sd * 0.15, sy - 0.2, 0.05]], (t) => 0.034 - t * 0.008, 16, 8), m.body));
            rider.add(mesh(new T.TorusGeometry(0.022, 0.006, 6, 16), m.gold, sd * 0.15, sy - 0.215, 0.05, { ry: Math.PI / 2 }));
        }
        // Голова и шлем: конический, с наносником и плюмажем
        const hy = sy + 0.315;
        // Глухой шлем-ведро со смотровой щелью
        rider.add(mesh(new T.CylinderGeometry(0.055, 0.06, 0.11, 22), m.body, 0, hy + 0.01, 0));
        rider.add(mesh(new T.CylinderGeometry(0.057, 0.055, 0.014, 22), m.gold, 0, hy + 0.07, 0));
        rider.add(mesh(new T.BoxGeometry(0.08, 0.011, 0.012), m.dark, 0, hy + 0.025, 0.057));
        rider.add(mesh(new T.BoxGeometry(0.011, 0.05, 0.012), m.gold, 0, hy - 0.002, 0.059));
        rider.add(mesh(taperedTube([[0, hy + 0.07, 0], [0, hy + 0.12, -0.05], [0, hy + 0.09, -0.12], [0, hy + 0.02, -0.16]], (t) => 0.024 * (1 - t) + 0.006, 18, 8), m.orb));
        // Плащ за спиной
        const capePts = profile([['M', 0.045, sy + 0.25], ['Q', 0.12, sy + 0.2, 0.13, sy + 0.02], ['L', 0.14, sy - 0.06]], 10);
        rider.add(mesh(folds(lathe(capePts, 30, Math.PI * 0.6, Math.PI * 0.8), sy + 0.2, sy - 0.06, 8, 0.1), m.cloth));
        // Левая рука держит поводья, правая — копьё
        rider.add(mesh(taperedTube([[-0.09, sy + 0.21, 0], [-0.1, sy + 0.13, 0.05], [-0.05, sy + 0.1, 0.12]], (t) => 0.026 - t * 0.006, 14, 8), m.body));
        rider.add(mesh(new T.SphereGeometry(0.022, 12, 8), m.skin, -0.05, sy + 0.1, 0.13));
        rider.add(mesh(taperedTube([[0.09, sy + 0.21, 0], [0.13, sy + 0.14, 0.02], [0.125, sy + 0.12, 0.08]], (t) => 0.026 - t * 0.006, 14, 8), m.body));
        rider.add(mesh(new T.SphereGeometry(0.022, 12, 8), m.skin, 0.125, sy + 0.12, 0.085));
        // Копьё: древко наклонено вперёд, золотой наконечник, вымпел, светящийся камень у острия
        const lance = new T.Group();
        const L = 0.95;
        lance.add(mesh(new T.CylinderGeometry(0.011, 0.016, L, 12), m.gold, 0, L / 2, 0));
        lance.add(mesh(new T.CylinderGeometry(0.03, 0.012, 0.06, 14), m.gold, 0, 0.26, 0));
        lance.add(mesh(new T.ConeGeometry(0.024, 0.11, 4), m.gold, 0, L + 0.055, 0));
        lance.add(mesh(new T.OctahedronGeometry(0.018, 0), m.orb, 0, L - 0.01, 0));
        const flag = new T.Shape();
        flag.moveTo(0, 0); flag.lineTo(0.13, -0.035); flag.lineTo(0.08, -0.055); flag.lineTo(0.12, -0.085); flag.lineTo(0, -0.1); flag.lineTo(0, 0);
        lance.add(mesh(extrude(flag, 0.004, 0.002, 1, 4), m.cloth, 0.01, L - 0.06, 0, { ry: Math.PI / 2 }));
        lance.position.set(0.13, sy - 0.15, -0.16);
        lance.rotation.x = 0.62;   // острие — вперёд и вверх
        rider.add(lance);
        rider.position.set(0, 0, -0.13);
        g.add(rider);
        return g;
    }


    // ---------- Сова: время от времени пролетает над доской (полёт — в board3d.js, flyOwl) ----------
    let owlTpl = null;
    function makeOwl() {
        if (owlTpl) return owlTpl.clone(true);
        const g = new T.Group();
        const feather = new T.MeshStandardMaterial({ color: '#8a6a4a', roughness: 0.85, side: T.DoubleSide });
        const belly = new T.MeshStandardMaterial({ color: '#e6d6bb', roughness: 0.9 });
        const face = new T.MeshStandardMaterial({ color: '#f1e6d2', roughness: 0.9 });
        const dark = new T.MeshStandardMaterial({ color: '#3a2a1c', roughness: 0.7 });
        const eye = new T.MeshStandardMaterial({ color: '#ffb52e', emissive: '#ff9a1a', emissiveIntensity: 1.1, roughness: 0.3 });
        const pupil = new T.MeshStandardMaterial({ color: '#0b0806', roughness: 0.2 });
        // Тело вытянуто по полёту (+z — вперёд)
        g.add(mesh(CM.G.ellipsoid(0.13, 0.12, 0.2, 24, 16), feather, 0, 0, 0));
        g.add(mesh(CM.G.ellipsoid(0.1, 0.08, 0.16, 20, 12), belly, 0, -0.045, 0.01));
        // Голова, лицевой диск, глаза, клюв, «ушки»
        const hz = 0.17, hy = 0.06;
        g.add(mesh(new T.SphereGeometry(0.11, 24, 18), feather, 0, hy, hz));
        for (const sd of [-1, 1]) {
            g.add(mesh(new T.SphereGeometry(0.05, 16, 12), face, sd * 0.045, hy - 0.005, hz + 0.075, { s: [1, 1, 0.45] }));
            g.add(mesh(new T.SphereGeometry(0.026, 14, 10), eye, sd * 0.045, hy, hz + 0.098));
            g.add(mesh(new T.SphereGeometry(0.013, 10, 8), pupil, sd * 0.045, hy, hz + 0.12));
            g.add(mesh(new T.ConeGeometry(0.025, 0.07, 8), feather, sd * 0.07, hy + 0.1, hz + 0.01, { rz: -sd * 0.35 }));
        }
        g.add(mesh(new T.ConeGeometry(0.016, 0.045, 8), dark, 0, hy - 0.035, hz + 0.11, { rx: Math.PI / 2 + 0.5 }));
        // Хвост
        const tailShape = new T.Shape();
        tailShape.moveTo(-0.05, 0); tailShape.lineTo(0.05, 0); tailShape.lineTo(0.08, -0.16); tailShape.lineTo(0, -0.14); tailShape.lineTo(-0.08, -0.16); tailShape.lineTo(-0.05, 0);
        g.add(mesh(extrude(tailShape, 0.01, 0.005, 1, 4), feather, 0, 0.01, -0.16, { rx: -Math.PI / 2 + 0.15 }));
        // Крылья — на шарнирах (name 'wing'), машут вокруг оси z
        const wingShape = new T.Shape();
        wingShape.moveTo(0, 0.07);
        wingShape.bezierCurveTo(0.2, 0.11, 0.42, 0.06, 0.55, -0.02);
        for (let i = 0; i < 5; i++) {
            const x = 0.55 - i * 0.11;
            wingShape.lineTo(x - 0.04, -0.09 - (i < 3 ? 0.03 : 0));
            wingShape.lineTo(x - 0.11, -0.06);
        }
        wingShape.lineTo(0, -0.08);
        wingShape.lineTo(0, 0.07);
        const wingGeo = extrude(wingShape, 0.012, 0.006, 1, 10);
        wingGeo.rotateX(-Math.PI / 2);   // плоскость крыла — горизонтальная (x — размах, z — вперёд)
        for (const sd of [-1, 1]) {
            const pivot = new T.Group();
            pivot.name = sd < 0 ? 'wingL' : 'wingR';
            pivot.position.set(sd * 0.09, 0.04, 0.02);
            const w = mesh(wingGeo, feather, 0, 0, 0, { s: [sd, 1, 1] });
            pivot.add(w);
            // Светлая полоска маховых перьев
            pivot.add(mesh(new T.BoxGeometry(0.34, 0.006, 0.02), belly, sd * 0.3, 0.008, -0.01, { shadow: false }));
            g.add(pivot);
        }
        owlTpl = g;
        return g.clone(true);
    }

    const BUILDERS = {
        k: (m) => mage(m, { sh: 0.74, R: 0.215, crown: 'king', sword: true, beard: true, cape: true, collar: true }),
        q: (m) => mage(m, { sh: 0.7, R: 0.235, waistR: 0.075, shR: 0.104, headR: 0.064, crown: 'queen', cape: true, hair: true, staff: true, staffTop: 0.02 }),
        b: (m) => mage(m, { sh: 0.62, R: 0.19, waistR: 0.095, shR: 0.115, hood: true, staff: true, crozier: true, hoodTip: 0.2, staffTop: 0.08 }),
        n: steed,
        r: tower,
        p: soldier
    };

    const NAMES = {
        w: { k: 'Архимаг Рассвета', q: 'Чародейка Рассвета', r: 'Белая башня', b: 'Волшебник Рассвета', n: 'Всадник Рассвета', p: 'Воин Рассвета' },
        b: { k: 'Владыка Полуночи', q: 'Колдунья Полуночи', r: 'Чёрная башня', b: 'Чернокнижник', n: 'Всадник Полуночи', p: 'Воин Полуночи' }
    };

    function buildPiece(type, color) {
        const g = BUILDERS[type](MATS[color]);
        CM.optimize(g);
        const box = new T.Box3().setFromObject(g);
        g.userData.height = box.max.y;
        g.userData.radius = 0.33;
        return g;
    }

    CM.Themes3D.magic = {
        key: 'magic',
        buildPiece,
        names: NAMES,
        // Маги парят над доской, скакун прыгает с «вставанием на дыбы»
        motion: 'float',
        faceOpponent: true,
        elevation: 50,
        fitHeight: 1.25,
        // Снимки для интерфейса: маги почти анфас, скакун — в профиль
        portraitYaw: (type) => (type === 'n' ? -1.15 : 0.35),
        // Над доской время от времени пролетает сова
        makeOwl
    };
})();

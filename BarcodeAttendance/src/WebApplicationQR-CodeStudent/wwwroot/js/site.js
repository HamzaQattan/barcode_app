(function () {
    'use strict';

    // Theme mode (light / dark) & 4-Theme Pack persistence matching Flutter ThemeController
    const THEME_KEY = 'barcode_web_theme';
    const PACK_KEY = 'barcode_web_theme_pack';
    const VALID_PACKS = ['studio', 'coastal', 'coral', 'terracotta'];
    const root = document.documentElement;

    function normalizePack(pack) {
        return VALID_PACKS.indexOf(pack) >= 0 ? pack : 'studio';
    }

    function applyTheme(mode) {
        if (mode === 'dark') {
            root.setAttribute('data-theme', 'dark');
        } else {
            root.removeAttribute('data-theme');
        }
    }

    function syncPackControls(pack) {
        document.querySelectorAll('.theme-dot[data-pack]').forEach((btn) => {
            const active = btn.getAttribute('data-pack') === pack;
            btn.classList.toggle('is-active', active);
            btn.setAttribute('aria-pressed', active ? 'true' : 'false');
        });
        document.querySelectorAll('[data-pack-card]').forEach((card) => {
            const active = card.getAttribute('data-pack-card') === pack;
            card.classList.toggle('is-active', active);
            card.setAttribute('aria-pressed', active ? 'true' : 'false');
        });
    }

    function applyThemePack(pack) {
        const clean = normalizePack(pack);
        root.setAttribute('data-theme-pack', clean);
        syncPackControls(clean);
        if (window.BarcodeThemeArt) {
            window.BarcodeThemeArt.renderHeroPatterns(clean);
            window.BarcodeThemeArt.refreshMountedQrCards();
        }
        window.dispatchEvent(new CustomEvent('barcode:themepack', { detail: { pack: clean } }));
    }

    const savedTheme = localStorage.getItem(THEME_KEY);
    if (savedTheme === 'dark' || savedTheme === 'light') {
        applyTheme(savedTheme);
    }

    const savedPack = normalizePack(localStorage.getItem(PACK_KEY) || root.getAttribute('data-theme-pack') || 'studio');
    root.setAttribute('data-theme-pack', savedPack);

    window.toggleAppTheme = function (explicitMode) {
        const current = root.getAttribute('data-theme') === 'dark' ? 'dark' : 'light';
        const next = explicitMode || (current === 'dark' ? 'light' : 'dark');
        localStorage.setItem(THEME_KEY, next);
        applyTheme(next);
        document.querySelectorAll('[data-theme-label]').forEach((el) => {
            el.textContent = next === 'dark' ? 'داكن' : 'فاتح';
        });
    };

    window.setAppThemePack = function (pack) {
        const clean = normalizePack(pack);
        localStorage.setItem(PACK_KEY, clean);
        applyThemePack(clean);
    };

    document.addEventListener('DOMContentLoaded', () => {
        const currentPack = normalizePack(root.getAttribute('data-theme-pack') || savedPack);
        syncPackControls(currentPack);
        if (window.BarcodeThemeArt) {
            window.BarcodeThemeArt.renderHeroPatterns(currentPack);
            window.BarcodeThemeArt.renderPreviewThumbs();
        }
    });

    // Toast notification helper
    let toastTimer = null;
    window.showAppToast = function (message) {
        let el = document.getElementById('app-toast');
        if (!el) {
            el = document.createElement('div');
            el.id = 'app-toast';
            el.className = 'toast-float';
            document.body.appendChild(el);
        }
        el.textContent = message;
        el.classList.add('is-visible');
        clearTimeout(toastTimer);
        toastTimer = setTimeout(() => el.classList.remove('is-visible'), 2600);
    };

    // Copy helper for invite codes
    window.copyCodeText = function (code) {
        if (navigator.clipboard && navigator.clipboard.writeText) {
            navigator.clipboard.writeText(code).then(() => {
                window.showAppToast('تم نسخ الرمز: ' + code);
            });
        } else {
            window.showAppToast('الرمز: ' + code);
        }
    };

    // Modal open/close helpers
    window.openAppModal = function (id) {
        const el = document.getElementById(id);
        if (el) el.classList.add('is-open');
    };

    window.closeAppModal = function (id) {
        const el = document.getElementById(id);
        if (el) el.classList.remove('is-open');
    };

    document.addEventListener('click', (e) => {
        if (e.target && e.target.classList && e.target.classList.contains('app-modal-backdrop')) {
            e.target.classList.remove('is-open');
        }
    });

    // Reveal side navigation toggle (smooth slide + scale reveal of side menu)
    function setRevealNav(open) {
        const panel = document.getElementById('reveal-nav-panel');
        const toggle = document.getElementById('reveal-nav-toggle');
        if (!panel) return;
        document.body.classList.toggle('is-reveal-nav-open', !!open);
        panel.setAttribute('aria-hidden', open ? 'false' : 'true');
        if (toggle) toggle.setAttribute('aria-expanded', open ? 'true' : 'false');
    }

    window.toggleRevealNav = function (explicit) {
        const next = typeof explicit === 'boolean'
            ? explicit
            : !document.body.classList.contains('is-reveal-nav-open');
        setRevealNav(next);
    };

    document.addEventListener('DOMContentLoaded', () => {
        const scrim = document.getElementById('reveal-stage-scrim');
        if (scrim) {
            scrim.addEventListener('click', () => setRevealNav(false));
        }
    });

    document.addEventListener('keydown', (e) => {
        if (e.key === 'Escape' && document.body.classList.contains('is-reveal-nav-open')) {
            setRevealNav(false);
        }
    });
})();

(function () {
    'use strict';

    // Theme persistence matching Flutter ThemeController (light / dark)
    const THEME_KEY = 'barcode_web_theme';
    const root = document.documentElement;

    function applyTheme(mode) {
        if (mode === 'dark') {
            root.setAttribute('data-theme', 'dark');
        } else {
            root.removeAttribute('data-theme');
        }
    }

    const savedTheme = localStorage.getItem(THEME_KEY);
    if (savedTheme === 'dark' || savedTheme === 'light') {
        applyTheme(savedTheme);
    }

    window.toggleAppTheme = function (explicitMode) {
        const current = root.getAttribute('data-theme') === 'dark' ? 'dark' : 'light';
        const next = explicitMode || (current === 'dark' ? 'light' : 'dark');
        localStorage.setItem(THEME_KEY, next);
        applyTheme(next);
        document.querySelectorAll('[data-theme-label]').forEach((el) => {
            el.textContent = next === 'dark' ? 'داكن' : 'فاتح';
        });
    };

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
})();

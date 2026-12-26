// Turnstile host page for the mobile and Windows apps (docs/superpowers/plans/2026-12-12-android-turnstile.md).
// Loaded in a WebView from <web app URL>/app-captcha/?sitekey=..&theme=..&attempt=..
// Talks to the app over the JavaScript channel `CaptchaBridge`; one JSON string per message.
(function () {
  'use strict';

  var WIDTH = 300;
  var widgetId = null;

  // Android and iOS put the channel on window. The Windows WebView2 plugin declares
  // it as a global const, which is not a window property, so it is read by name.
  function bridge() {
    if (window.CaptchaBridge) return window.CaptchaBridge;
    return typeof CaptchaBridge !== 'undefined' ? CaptchaBridge : null;
  }

  function post(message) {
    try {
      var channel = bridge();
      if (channel && typeof channel.postMessage === 'function') {
        channel.postMessage(JSON.stringify(message));
      }
    } catch (e) {
      // The app is gone; nothing to report to.
    }
  }

  function applyScale() {
    var el = document.getElementById('widget');
    if (!el) return;
    var scale = Math.min(1, window.innerWidth / WIDTH);
    el.style.transform = scale < 1 ? 'scale(' + scale + ')' : '';
  }

  window.captchaReset = function () {
    if (widgetId === null || !window.turnstile) return;
    window.turnstile.reset(widgetId);
  };

  var params = new URLSearchParams(window.location.search);
  var siteKey = params.get('sitekey') || '';
  var theme = params.get('theme') === 'dark' ? 'dark' : 'light';

  applyScale();
  window.addEventListener('resize', applyScale);

  if (!/^[0-9A-Za-z_-]{10,100}$/.test(siteKey)) {
    post({ type: 'error', code: 'sitekey' });
    return;
  }

  function render() {
    try {
      widgetId = window.turnstile.render('#widget', {
        sitekey: siteKey,
        theme: theme,
        language: 'en',
        callback: function (token) {
          post({ type: 'token', token: token });
        },
        'expired-callback': function () {
          post({ type: 'expired' });
        },
        'timeout-callback': function () {
          post({ type: 'expired' });
        },
        'error-callback': function (code) {
          post({ type: 'error', code: String(code) });
          return true;
        },
        'unsupported-callback': function () {
          post({ type: 'unsupported' });
        },
      });
      post({ type: 'ready' });
    } catch (e) {
      post({ type: 'error', code: 'render' });
    }
  }

  var script = document.createElement('script');
  script.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';
  script.async = true;
  script.onload = render;
  script.onerror = function () {
    post({ type: 'error', code: 'script' });
  };
  document.head.appendChild(script);
})();

(function () {
  'use strict';

  var REPO = 'Amin-Mashayekhan/Salaat-Aviny-Prayer-Times';
  var DOWNLOAD = 'https://github.com/' + REPO + '/releases/latest/download/';
  var LANGS = ['fa', 'en', 'ar'];
  var RTL = { fa: true, ar: true, en: false };

  // Screenshots shown for each language: [file, caption key].
  var GALLERY = {
    en: [['home-en', 'cap.home'], ['qibla-street-en', 'cap.qibla'], ['qibla-satellite-en', 'cap.sat'],
         ['timetable-en', 'cap.timetable'], ['settings-en', 'cap.settings'], ['home-en-dark', 'cap.dark']],
    fa: [['home-fa', 'cap.home'], ['qibla-fa', 'cap.qibla'], ['timetable-fa', 'cap.timetable'],
         ['settings-fa', 'cap.settings'], ['qibla-satellite-en', 'cap.sat']],
    ar: [['home-ar', 'cap.home'], ['qibla-ar', 'cap.sat'], ['timetable-ar', 'cap.timetable'],
         ['settings-ar', 'cap.settings'], ['qibla-street-en', 'cap.qibla']]
  };
  var HERO = { en: 'home-en', fa: 'home-fa', ar: 'home-ar' };

  // Release file names. Releases up to 1.1.0 used the older names on the
  // right; the page links to whichever name the latest release has.
  var OLD_NAMES = {
    'Salaat-Windows-x64-Installer.exe': 'Salaat-Setup.exe',
    'Salaat-Windows-x64-Portable.zip': 'Salaat-windows-x64.zip',
    'Salaat-Android.apk': 'Salaat-android.apk',
    'Salaat-Linux-x64.tar.gz': 'Salaat-linux-x64.tar.gz',
    'Salaat-macOS.zip': 'Salaat-macos.zip',
    'Salaat-Checksums-SHA256.txt': 'SHA256SUMS.txt'
  };
  // The file the big button offers on each system, with its label keys.
  var OFFER = {
    windows: { file: 'Salaat-Windows-x64-Installer.exe', label: 'hero.download', sub: 'hero.sub' },
    android: { file: 'Salaat-Android.apk', label: 'hero.downloadAndroid', sub: 'hero.subAndroid' },
    mac: { file: 'Salaat-macOS.zip', label: 'hero.downloadMac', sub: 'hero.subMac' },
    linux: { file: 'Salaat-Linux-x64.tar.gz', label: 'hero.downloadLinux', sub: 'hero.subLinux' }
  };
  var assetNames = null; // names in the latest release, once known
  var offered = null;    // the OFFER entry the big button shows

  // The name to link to: the new name, or the old one when only that exists.
  function fileName(name) {
    if (assetNames && assetNames.indexOf(name) < 0 && OLD_NAMES[name] &&
        assetNames.indexOf(OLD_NAMES[name]) >= 0) return OLD_NAMES[name];
    return name;
  }
  function hasFile(name) {
    return !!assetNames && assetNames.indexOf(fileName(name)) >= 0;
  }

  function safeGet(key) {
    try { return window.localStorage.getItem(key); } catch (e) { return null; }
  }
  function safeSet(key, value) {
    try { window.localStorage.setItem(key, value); } catch (e) { /* private mode */ }
  }

  function detectLanguage() {
    var saved = safeGet('salaat-site-lang');
    if (saved && LANGS.indexOf(saved) >= 0) return saved;
    var list = navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language || 'en'];
    for (var i = 0; i < list.length; i++) {
      var code = String(list[i]).toLowerCase().slice(0, 2);
      if (LANGS.indexOf(code) >= 0) return code;
    }
    return 'en';
  }

  function detectOs() {
    var ua = (navigator.userAgentData && navigator.userAgentData.platform) || navigator.platform || '';
    var agent = navigator.userAgent || '';
    var text = (ua + ' ' + agent).toLowerCase();
    if (/android/.test(text)) return 'android';
    if (/iphone|ipad|ipod/.test(text)) return 'ios';
    if (/win/.test(text)) return 'windows';
    if (/mac/.test(text)) return 'mac';
    if (/linux|x11|cros/.test(text)) return 'linux';
    return 'other';
  }

  var lang = detectLanguage();
  var os = detectOs();

  function t(key) {
    var table = window.STRINGS[lang] || window.STRINGS.en;
    return table[key] !== undefined ? table[key] : window.STRINGS.en[key] || key;
  }

  function renderGallery() {
    var box = document.getElementById('gallery');
    box.innerHTML = '';
    GALLERY[lang].forEach(function (entry) {
      var figure = document.createElement('figure');
      figure.className = 'shot';
      var link = document.createElement('a');
      link.href = 'img/' + entry[0] + '.png';
      link.target = '_blank';
      link.rel = 'noopener';
      var img = document.createElement('img');
      img.src = 'img/' + entry[0] + '.png';
      img.loading = 'lazy';
      img.width = 1184;
      img.height = 792;
      img.alt = t(entry[1]);
      link.appendChild(img);
      var caption = document.createElement('figcaption');
      caption.textContent = t(entry[1]);
      figure.appendChild(link);
      figure.appendChild(caption);
      box.appendChild(figure);
    });
  }

  function apply() {
    document.documentElement.lang = lang;
    document.documentElement.dir = RTL[lang] ? 'rtl' : 'ltr';
    var nodes = document.querySelectorAll('[data-i18n],[data-i18n-html]');
    for (var i = 0; i < nodes.length; i++) {
      var key = nodes[i].getAttribute('data-i18n') || nodes[i].getAttribute('data-i18n-html');
      nodes[i].innerHTML = t(key);
    }
    var buttons = document.querySelectorAll('.langs button');
    for (var j = 0; j < buttons.length; j++) {
      buttons[j].setAttribute('aria-pressed', buttons[j].getAttribute('data-lang') === lang ? 'true' : 'false');
    }
    document.getElementById('hero-image').src = 'img/' + HERO[lang] + '.png';
    document.getElementById('hero-image').alt = t('cap.home');
    renderGallery();
    showVersion(window.__latest || null);
    showOffer();
    showFileNames();
  }

  // Every file name shown in <code> and every download link follow fileName().
  function showFileNames() {
    var codes = document.querySelectorAll('code');
    for (var i = 0; i < codes.length; i++) {
      var shown = codes[i].getAttribute('data-file') || codes[i].textContent;
      if (!OLD_NAMES[shown]) continue;
      codes[i].setAttribute('data-file', shown);
      codes[i].textContent = fileName(shown);
    }
    var links = document.querySelectorAll('[data-asset]');
    for (var j = 0; j < links.length; j++) {
      links[j].href = DOWNLOAD + fileName(links[j].getAttribute('data-asset'));
    }
  }

  function showOffer() {
    var main = document.getElementById('main-download');
    if (!offered) {
      // No file for this system (yet): point at the table, where its row is highlighted.
      main.href = '#download';
      document.getElementById('os-note').hidden = false;
      return;
    }
    main.href = DOWNLOAD + fileName(offered.file);
    document.getElementById('main-download-label').textContent = t(offered.label);
    document.getElementById('main-download-sub').textContent = t(offered.sub);
    document.getElementById('os-note').hidden = true;
  }

  function wireDownloads() {
    var rows = document.querySelectorAll('tbody tr');
    for (var r = 0; r < rows.length; r++) {
      if (rows[r].className.indexOf('os-' + os) >= 0) rows[r].className += ' me';
    }
    // Windows is offered before the release list arrives (it is in every
    // release); the other systems once the list shows their file.
    if (os === 'windows') offered = OFFER.windows;
  }

  function showVersion(release) {
    var line = document.getElementById('version-line');
    if (!release) {
      line.textContent = t('ver.none');
      return;
    }
    line.textContent = t('ver.latest') + ': ' + release.tag_name;
  }

  // Rows whose file is not in the latest release say "not available yet"
  // instead of offering a link that would fail.
  function markMissing(release) {
    var rows = document.querySelectorAll('tr[data-needs]');
    for (var i = 0; i < rows.length; i++) {
      rows[i].classList.toggle('missing', !hasFile(rows[i].getAttribute('data-needs')));
    }
  }

  // The big button offers this system's file once the latest release has it.
  function offerForSystem() {
    var entry = OFFER[os];
    offered = entry && hasFile(entry.file) ? entry : null;
  }

  function loadVersion() {
    if (!window.fetch) return;
    fetch('https://api.github.com/repos/' + REPO + '/releases/latest', { headers: { Accept: 'application/vnd.github+json' } })
      .then(function (response) { return response.ok ? response.json() : null; })
      .then(function (release) {
        if (release && release.tag_name) {
          window.__latest = release;
          assetNames = (release.assets || []).map(function (a) { return a.name; });
          showVersion(release);
          markMissing(release);
          offerForSystem();
          showOffer();
          showFileNames();
        }
      })
      .catch(function () { /* offline or rate limited: keep the default line */ });
  }

  document.querySelector('.langs').addEventListener('click', function (event) {
    var button = event.target.closest('button[data-lang]');
    if (!button) return;
    lang = button.getAttribute('data-lang');
    safeSet('salaat-site-lang', lang);
    apply();
  });

  wireDownloads();
  apply();
  loadVersion();
})();

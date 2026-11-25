# 🖱️ MousecapeSafe for macOS

> **Безопасный менеджер курсоров для macOS с автоконвертацией любых ZIP/папок и швейцарским интерфейсом.**  
> *Полная переработка на memory-safe Swift, автодекодер Windows-курсоров (`.cur`, `.ani`, `.inf`), совместимость с macOS 26/27 (`ArrowS`/`IBeamS`) и надёжное восстановление после перезагрузки.*

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13.0%2B%20%7C%2027.0%2B-blue?style=for-the-badge&logo=apple" alt="macOS" />
  <img src="https://img.shields.io/badge/Architecture-Apple%20Silicon%20%26%20Intel-orange?style=for-the-badge" alt="Architecture" />
  <img src="https://img.shields.io/badge/Memory%20Safe-Swift%206.4-F05138?style=for-the-badge&logo=swift" alt="Swift" />
  <img src="https://img.shields.io/badge/CPU%20Usage-0.0%25%20Idle-brightgreen?style=for-the-badge" alt="CPU Usage" />
  <img src="https://img.shields.io/badge/Vibecoded%20with-Antigravity-8A2BE2?style=for-the-badge&logo=google" alt="Vibecoded with Antigravity" />
  <img src="https://img.shields.io/badge/License-BSD%20Non--Commercial-green?style=for-the-badge" alt="License" />
</p>

> 🔱 **О проекте, авторстве и вайбкоде:**  
> **MousecapeSafe** — глубоко переработанный и защищённый форк проекта **[Mousecape](https://github.com/alexzielenski/Mousecape)** разработчика *Alex Zielenski*.  
> Проект создан и поддерживается **[@minosssh1](https://github.com/minosssh1)** с помощью **вайбкодинга (vibecoding)** в тандеме с AI-ассистентом **Antigravity** (Google DeepMind).  
> В форке приложение переписано на безопасном **Swift** с Hardened Runtime и строгими проверками границ, добавлен автоконвертер любых `.zip`-архивов и папок с курсорами Windows (`.cur`, `.ani`, `.inf`, `.png`), исправлен сброс курсоров на macOS 26/27 при переключении окон (`ArrowS`/`IBeamS`), починено автовосстановление после перезагрузки (`AnyHost` + LaunchAgent), а интерфейс переосмыслен в стиле **Curated Swiss Specimen Grid**.

---

<p align="center">
  <b>🇷🇺 Русский</b> &nbsp;&nbsp;&nbsp;&nbsp; | &nbsp;&nbsp;&nbsp;&nbsp; <a href="README_en.md"><b>🇺🇸 English</b></a>
</p>

---

<p align="center">
  <img src="assets/demo_apply_persist_ru.gif" width="720" alt="MousecapeSafe Применение тем и сохранность при смене окон" />
</p>

<p align="center">
  <img src="assets/demo_zip_import_ru.gif" width="720" alt="MousecapeSafe Автоконвертация ZIP и папок с курсорами" />
</p>

<p align="center">
  <details>
    <summary><b>📸 Скриншоты интерфейса, редактора и настроек (Нажмите, чтобы развернуть)</b></summary>
    <br/>
    <p align="center">
      <img src="assets/screenshots/library_main.png" width="430" alt="MousecapeSafe Библиотека и Specimen Inspector" />
      &nbsp;&nbsp;&nbsp;&nbsp;
      <img src="assets/screenshots/editor_detail.png" width="440" alt="MousecapeSafe Редактор спрайтов и HotSpot" />
    </p>
    <br/>
    <p align="center">
      <img src="assets/screenshots/preferences.png" width="380" alt="MousecapeSafe Настройки и LaunchAgent" />
    </p>
  </details>
</p>

### 📌 Почему MousecapeSafe?

В оригинальном непатченном Mousecape на современных версиях macOS накопилось несколько критических проблем:
1. **Уязвимости и ошибки памяти:** Отсутствие строгой проверки границ бинарных спрайтов, риски переполнения целых чисел, небезопасной работы с файлами и ZIP-бомбами при импорте чужих тем.
2. **Сброс курсора при смене окна на macOS 26/27:** Новая macOS задействует отдельные системные алиасы (`ArrowS`, `IBeamS`), из-за чего кастомный курсор пропадал при каждом переключении между окнами.
3. **Сброс после перезагрузки и ручная возня с Windows-архивами:** Настройки не фиксировались на уровне `AnyHost` для раннего восстановления, а скачанные `.zip` или папки с `.cur`/`.ani`/`.inf` нельзя было просто бросить в окно и сразу применить.

**MousecapeSafe** решает все эти задачи из коробки, сохраняя все классические функции редактора и не нагружая процессор в фоне (**0.0% CPU в простое**).

---

### 🚀 Возможности MousecapeSafe

| Возможность | Описание |
|---|---|
| 🛡️ **100% Memory-Safe Swift + Hardened** | Нативная архитектура на Swift с проверкой размеров файлов, защитой от Zip-Slip / Zip-бомб / симлинков и пропатченным `mousecloak`. |
| 📦 **Импорт любых ZIP и папок** | Перетащите `.zip`, папку с курсорами, `.cur`, `.ani`, `.inf`, `.png` или `.MightyMouse` — встроенный декодер соберёт HiDPI `.cape` и предложит сразу применить. |
| 🪟 **Фикс macOS 26/27 (Tahoe)** | Автоматический алиасинг `com.apple.coregraphics.ArrowS` и `IBeamS` — курсор больше не слетает при переключении окон. |
| 🔄 **Сохранность после перезагрузки** | LaunchAgent (`LimitLoadToSessionType = Aqua`) с `AnyHost`-синхронизацией и реакцией на вход, пробуждение, разблокировку экрана и смену дисплеев. |
| 📐 **Curated Swiss Specimen Grid** | Два столбца с `1px`-сеткой, авто-калибровкой контраста под светлые/тёмные курсоры (`AUTO \| LIGHT \| DARK \| GRID`) и встроенным живым тестом (`LIVE CURSOR TESTBED`). |
| 🎯 **HiDPI Редактор (1x–10x)** | Полный редактор метаданных, спрайт-листов анимации (до 24 кадров), точной точки `HotSpot` и поддержкой режима для левшей. |
| 💻 **Безопасный CLI (`mousecape-safe`)** | Полнофункциональная утилита командной строки для применения, дампа, экспорта, масштабирования и конвертации тем. |
| 🔋 **0.0% CPU в режиме ожидания** | Событийная подписка на уведомления WindowServer и NSWorkspace без фонового опроса в цикле. |

---

### 📦 Установка

#### Вариант 1: Готовый установщик (DMG)
1. Скачайте **`MousecapeSafe-Installer.dmg`** из раздела [Releases](https://github.com/minosssh1/MousecapeSafe/releases).
2. Откройте образ и перетащите **MousecapeSafe** в папку **Applications**.
3. Запустите приложение, выберите или перетащите набор курсоров и нажмите **Apply**.
4. Для автоприменения после перезагрузки убедитесь, что в **Settings** (⌘,) включён **Persistence Daemon (LaunchAgent)**.

#### Вариант 2: Сборка из исходников
Требуется только Apple Command Line Tools (`swiftc` и `clang`, полный Xcode не обязателен):
```bash
git clone https://github.com/minosssh1/MousecapeSafe.git
cd MousecapeSafe
./MousecapeSafe/build.sh
open ./MousecapeSafe.app
```

---

### 📄 Лицензия и благодарности

- **Оригинальный проект Mousecape:** Copyright © 2013–2014 **[Alex Zielenski](https://github.com/alexzielenski)**.
- **Форк MousecapeSafe, защита, конвертер и новый UI:** Copyright © 2026 **[minosssh1](https://github.com/minosssh1)**.
- **Разработка & Вайбкодинг:** Создано совместно с **Antigravity** (Google DeepMind).
- Распространяется на условиях оригинальной лицензии [LICENSE](LICENSE) (3-clause BSD с запретом коммерческого использования без согласия автора оригинала).

<p align="center">
  <img alt="tapIn: eat, train, track. Two phones showing calories left and a lift going up" src="docs/media/banner.webp" width="100%" />
</p>

<h3 align="center">Food, gym and habits in one Android app</h3>

<p align="center">
  Free. No account, no ads, and your log stays on your phone.
</p>

<p align="center">
  <a href="https://github.com/dakshhpanchal/tapIn/releases/latest"><img alt="Download the latest release" src="https://img.shields.io/github/v/release/dakshhpanchal/tapIn?style=for-the-badge&label=Download&color=e4713d&labelColor=0b0b0d" /></a>
  <img alt="Android 8 and newer" src="https://img.shields.io/badge/Android-8%2B-ffffff?style=for-the-badge&labelColor=0b0b0d" />
  <a href="LICENSE"><img alt="GPL-3.0 licence" src="https://img.shields.io/badge/licence-GPL--3.0-ffffff?style=for-the-badge&labelColor=0b0b0d" /></a>
</p>

<p align="center">
  <a href="#what-it-does">What it does</a>
  &nbsp;&nbsp;
  <a href="#install">Install</a>
  &nbsp;&nbsp;
  <a href="#privacy">Privacy</a>
  &nbsp;&nbsp;
  <a href="#build-from-source">Build</a>
  &nbsp;&nbsp;
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

<p align="center">
  <img alt="Five phones showing tapIn's Habits, Diary, Home, exercise chart and Trends screens" src="docs/media/film.webp" width="100%" />
</p>

## What it does

<table>
  <tr>
    <td width="50%"><img alt="Close-up of the Home screen: calories left for the day" src="docs/media/food.webp" /></td>
    <td width="50%">
      <h3>Log what's on your plate</h3>
      <p>Over 1,500 Indian foods and dishes, offline, counted the way you eat them: 2 rotis, 1 bowl of dal, 1 dosa. Packets go in by barcode.</p>
      <p>Carbs, fat and protein sit against your own targets, along with fibre, iron, calcium and more.</p>
    </td>
  </tr>
  <tr>
    <td>
      <h3>Know what to beat</h3>
      <p>Every set shows last time's weight, reps and RIR right under today's boxes. Tick it, or do more.</p>
      <p>The running workout stays on your lock screen, and every exercise keeps its own chart from the first session to the latest.</p>
    </td>
    <td><img alt="Two phones: an exercise chart, and every lift from first to latest" src="docs/media/gym.webp" /></td>
  </tr>
  <tr>
    <td><img alt="Close-up of the weight chart going down over two months" src="docs/media/trends.webp" /></td>
    <td>
      <h3>See the week, not the day</h3>
      <p>Weekly averages for weight, calories, protein and steps, compared with the week before.</p>
      <p>After about two weeks of logs, tapIn works out what you really burn from what you ate and what your weight did.</p>
    </td>
  </tr>
  <tr>
    <td>
      <h3>Keep the small things going</h3>
      <p>Habits with any rhythm, reminders and home-screen widgets. Miss a day and the score dips. It doesn't reset.</p>
      <p>Coming from Loop Habit Tracker? Import your backup.</p>
    </td>
    <td><img alt="Three phones showing the Habits list and one habit's calendar and score" src="docs/media/habits.webp" /></td>
  </tr>
</table>

<p align="center"><sub>Every screen is the real app, filled with sample data.</sub></p>

<details>
<summary><b>The full feature list</b></summary>

### Food

| | | |
| :--: | :-- | :-- |
| 🍎 | **Food logging** | Search Open Food Facts and the food databases built into the app, scan a barcode, or quick-add calories. Search puts the word you typed and the foods you eat most first, forgives small typos, and prefers your country's databases and Open Food Facts. A quick add reads as "1 serving", and any food can be taken off Recents from its menu without touching your diary. |
| 🌍 | **Foods by region** | Fruit, vegetables and dishes differ from place to place, so the app carries food databases for several countries and searches yours first: the Indian Food Composition Tables and INDB for India, CoFID for the UK, the Canadian Nutrient File, AFCD for Australia, and USDA everywhere. They work offline. They are listed under [More](#more). |
| 🍽️ | **My foods** | Custom foods and recipes live together under one list. A recipe is a food made of ingredients, and a "New food" toggle covers both. Every food can have a photo, and a scanned product you edit is kept as your own version. Deleting a food or recipe never touches your diary. For a logged recipe you can change the ingredients of that one entry. |
| 📓 | **Diary** | Breakfast, lunch, dinner and snacks on a calendar. Entries show the amount the way you logged it, such as "1.5 servings", not only grams. |
| 🎯 | **Targets** | Type your calorie goal directly. Macros are three linked fields, in percent and grams, that rebalance together. |
| 📈 | **Trends** | 7 day to all-time views with the average calories next to the chart, surplus or deficit against goal, macro averages, protein per kg, weight, streaks and best and worst days. Every average shows the dates it covers, and the tab opens on the range you picked last time. Only finished days count, so today joins your averages tomorrow instead of dragging them down half-logged. |
| 💧 | **Water and fasting** | Water tracking you can switch off in Settings, plus an optional fasting timer. |

### Gym

| | | |
| :--: | :-- | :-- |
| 📋 | **Workouts** | Build your own workouts and exercises. Tapping a workout shows what's in it, and Start begins logging. While you train, new exercises and sets, their order, weights, machine settings and plates/kg carry into the plan; removing or skipping asks whether the plan should change too. Renaming an exercise updates your plans and past workouts. |
| 🔔 | **Live workout notification** | A running workout shows in the status bar with its timer and in a lock screen card with a progress bar that fills as you tick sets. On Android 16 and later it is a Live Update; on older versions it is an ordinary ongoing notification. |
| ⚡ | **Fast logging** | Each set shows what you lifted last time. Tick it off, or change the weight and reps first. |
| 🛠️ | **Per-exercise details** | A machine setting, a note for next time, and an optional plate counter for barbell lifts. |
| ↕️ | **Flexible sessions** | Skip an exercise or a single set, reorder exercises, and edit a workout after you logged it. |
| 🧘 | **Rest days** | Log a rest day, today or any day that has passed, so a gap in the week is a choice you made, not a blank. Today's workout or rest day also shows on Home, above Breakfast. |
| 📊 | **Progress** | Workouts per week and your week streak, a search, sort and grouping for your exercises, and your newest records, counting more reps at your heaviest weight as well as a heavier weight. Open an exercise for a weight-and-reps chart in one of six looks (bars and line, butterfly, plateaus and more) and every workout in a list you can sort and group. Your choices are remembered. No estimates. |
| 🗂️ | **History** | The latest workouts on the Gym tab, and a full History screen you can search, sort and group by month or workout. Deleting a workout can be undone. |
| 🔁 | **Import and export** | Your workouts, with settings, notes and plates, go in and out as JSON. |

### Habits

| | | |
| :--: | :-- | :-- |
| ✅ | **Habits** | Yes-or-no and measurable habits with any frequency, on a grid of days you tick off. A habit's page has its score, history, calendar, streaks and how often by weekday. Today's habits can also be ticked on Home. |
| ⏰ | **Reminders** | Per habit, at the time and on the weekdays you pick, with Yes, No and Later on the notification. |
| 🧩 | **Home-screen widgets** | Check mark, history, score, streaks, frequency and target, for one habit or a stack of several. |
| 🔁 | **Import and export** | Takes in a full backup from Loop Habit Tracker, exports CSV, and is part of tapIn's own backup. |

### Everywhere

- **Dark mode** and **Material You colours** are two separate switches in Settings, so you can have either, both or neither.
- Water, steps, an optional fasting timer, and separate profiles on one phone.
- Imports your data from OpenNutriTracker, and adds or corrects products on Open Food Facts.

</details>

## Install

1. Open the [latest release](https://github.com/dakshhpanchal/tapIn/releases/latest) on your phone.
2. Download the file marked **arm64-v8a**. Older 32-bit phones need **armeabi-v7a**.
3. Open it, and allow installs from your browser when Android asks.

To update, install the newer file over the old one. Your data stays. The exception: versions released before January 3, 2027 are a separate app. To move from one of those, export a JSON backup in the old app, import it in the new one, and only then uninstall the old app. The release notes list the signing certificate's SHA-256 so you can check the file. tapIn is coming to Google Play.

## Privacy

No account, no sign-in, no ads, no analytics. Your profile, diary, weight, water and fasting history, foods, recipes and workouts live in local [Hive](https://pub.dev/packages/hive_ce) boxes encrypted with AES-256, with the key held in the Android Keystore. You can export everything as JSON at any time and import it again.

**What leaves your device.** These destinations, nothing else, and the last two only if you turn them on, plus one more, set out below, if you point the app at a server of your own:

| Destination | When | What is sent |
| :-- | :-- | :-- |
| [Open Food Facts](https://world.openfoodfacts.org/) | Food search, barcode scan, whenever a food's photograph is shown, and when you log in or send a product | The search term or barcode. A word search also sends your device's **language** code to rank results; the barcode lookup sends no locale at all. Your **country is never sent**. Requests identify the app as `tapIn/<version>`. If you choose to share or correct a product, the product fields you reviewed, your username and your password, which is sent only for that request |
| [Anthropic](https://www.anthropic.com/) | **Only if you save your own API key and pick Anthropic** | The meal line you type on the multi-item add screen, or a meal photo you choose to read there, and your app language |
| [OpenAI](https://openai.com/) | **Only if you save your own API key and pick OpenAI** | As the Anthropic row, plus the model you chose |
| [OpenRouter](https://openrouter.ai/) | **Only if you save your own API key and pick OpenRouter** | As the Anthropic row, plus the model you chose |
| [Sentry](https://sentry.io) | **Only if you opt in, and only if a crash-report address is configured in the build** | Crash traces, app and OS version, device model |

**And one destination this project cannot name.** Every row above is a company with a published policy you can hold it to. If you point the app at a server you run, the destination is a machine of your choosing, so this row states a **rule** rather than a party.

| Destination | When | What is sent |
| :-- | :-- | :-- |
| **The address you entered, and nothing else** | **From the moment you type a server address in Settings, not from when you save it**: when you change the address and leave the field, when you press *Load models*, when you save (the setup check), and each time a meal line or photo is read | A models-list request when you change the address or press *Load models*; a fixed example line and a bundled photograph on save; otherwise the meal line or the photo, your app language, and the model name you typed |

This is the one row you can falsify yourself: your own server's access log settles it. **No third party receives anything on this path**, which is not the same as the data staying put. It does leave the device, to the address you named, and only over `https://`: an `http://` address is refused.

**AI meal assistance** is off until you supply your own API key, or the address of a server you run, in Settings. It is marked Experimental, which is a claim about stability rather than accuracy. The model reads *language*, not nutrition: it returns a food name and, when you stated one, an amount, and every calorie and macro still comes from the food database. [How it is built](docs/ai-architecture.md) walks a typed meal and a photo end to end.

**Permissions:** camera (barcode scanning, meal photos), photo library (meal photos, exports), notifications (daily reminder, fasting timer, and the running-workout card; Android 16 also lists a non-prompting Live Updates permission for it), and internet (Open Food Facts lookups). The regional food databases are inside the app, so searching them sends nothing anywhere.

## More

<details>
<summary><b>Food databases by region</b></summary>

Searching "banana" in Mumbai, Manchester and Montreal should not return the same food. tapIn carries several food databases inside the app, so they work offline and need no account or server, and it searches the ones for your region first. The region comes from your phone, and you can pick another in **Settings → Food databases**, where each database can also be switched off and its credit read.

| Database | For | Foods | Licence |
| :-- | :-- | --: | :-- |
| [USDA FoodData Central](https://fdc.nal.usda.gov) (SR Legacy and Foundation Foods) | everywhere | 8,004 | CC0, public domain |
| [Indian Food Composition Tables 2017](https://www.nin.res.in/ebooks/IFCT2017.pdf), ICMR-NIN | India | 542 | Book values © ICMR-NIN; digital copy by Subhajit Sahu, AGPL-3.0 |
| [Indian Nutrient Databank (INDB)](https://github.com/lindsayjaacks/Indian-Nutrient-Databank-INDB-) (Indian dishes) | India | 1,000 | None stated; published as "publicly and freely available" |
| [CoFID](https://www.gov.uk/government/publications/composition-of-foods-integrated-dataset-cofid) | UK, Ireland | 2,853 | Open Government Licence v3.0 |
| [Canadian Nutrient File](https://www.canada.ca/en/health-canada/services/food-nutrition/healthy-eating/nutrient-data.html) | Canada | 5,690 | Health Canada: free use with credit |
| [Australian Food Composition Database](https://www.foodstandards.gov.au/science-data/food-nutrient-databases/afcd) | Australia, New Zealand | 1,588 | CC BY 4.0 |

Open Food Facts stays on for products and barcodes. The Indian tables also keep local names, so searching "palak" finds spinach and "kela" finds banana.

The databases are plain JSON files built by scripts in [`tool/food_packs`](tool/food_packs/README.md), which also explains how to add another country. Food data is reference data and can be wrong, so treat the numbers as estimates.

</details>

<details>
<summary><b>Adding to Open Food Facts</b></summary>

Food search and barcode scans use [Open Food Facts](https://world.openfoodfacts.org/), a free database run by volunteers. tapIn can also give back to it:

- **Add a missing product.** Scan a barcode that isn't found, tap **Add this product**, and enter what's on the package. If you're logged in you can then share it to Open Food Facts so the next person who scans it finds it.
- **Correct a wrong one.** Open a product that came from Open Food Facts and tap the flag in the top bar.

To do this, create a free account at [openfoodfacts.org](https://world.openfoodfacts.org/cgi/user.pl) and log in under **Settings → Data → Open Food Facts account**. Use your *username*, not your email.

Things worth knowing:

- Nothing is sent until you press Send on a form that shows you exactly what will be published. Implausible numbers (macros over 100 g per 100 g, sugars above carbs) are blocked first.
- Uploads are public, under your username, and become open data.
- Your password is stored encrypted on the phone and sent only to Open Food Facts, only when you log in or upload.
- An account does not raise the read limits. If scans say Open Food Facts is busy, that is rate limiting, and trying again in a minute usually works.

</details>

<details>
<summary><b>Moving over from OpenNutriTracker</b></summary>

1. In OpenNutriTracker, open **Settings → Export / Import App Data → Export**.
2. Copy the zip to your phone, or open it from there.
3. In tapIn, open **Settings → Export / Import App Data → Import** and pick the file.

The two apps are separate installs, so your original data stays where it was. The export format is described in [`docs/export-format.md`](docs/export-format.md).

</details>

## Build from source

You need [Flutter](https://docs.flutter.dev/get-started/install) (the version pinned in `pubspec.yaml`) and the Android SDK.

```sh
git clone https://github.com/dakshhpanchal/tapIn
cd tapIn
cp .env.example .env            # or create .env with the keys the app reads
flutter pub get
flutter gen-l10n
flutter run --flavor full       # debug build on a connected phone
```

A release build for a 64-bit phone:

```sh
flutter build apk --release --flavor full --target-platform android-arm64
adb install -r build/app/outputs/flutter-apk/app-full-release.apk
```

Release signing reads `android/key.properties`, which is gitignored. Keep your keystore backed up, because Android will refuse updates signed with a different key.

**Try it with sample data.** The `develop` flavor is a separate app (`in.tapinfit.app.develop`) that wipes itself on every launch and fills in a year of demo food, a push/pull/legs plan and eight weeks of workouts. It never touches the real app's data. It is where sample screenshots come from:

```sh
flutter run --flavor develop -t lib/dev/main_dev.dart
```

Run the checks with `flutter analyze` and `flutter test`.

<details>
<summary><b>Project layout</b></summary>

```
lib/
  core/        data sources, theme, shared widgets, DI (get_it)
  features/
    home/ diary/ trends/ profile/ settings/
    add_meal/ edit_meal/ meal_detail/ recipes/ scanner/
    gym/                  workouts, logging, progress, import/export
    habits/               habits, their scores, reminders and widgets
    off_account/          Open Food Facts login and uploads
    fasting/ onboarding/
  dev/         demo-data entry point, never reachable from a release build
assets/food_packs/   the regional food databases, as JSON
tool/food_packs/     scripts that build them from the public downloads
test/          unit, bloc and widget tests
```

It follows OpenNutriTracker's clean-architecture split (data, domain, presentation) with `flutter_bloc` for state, `get_it` for dependency injection and encrypted `hive_ce` for storage. [AGENTS.md](AGENTS.md) has the conventions, and [CONTRIBUTING.md](CONTRIBUTING.md) has how to send changes.

</details>

## Credits

tapIn is built on [**OpenNutriTracker**](https://github.com/simonoppowa/OpenNutriTracker) by Simon Oppowa and its contributors, and keeps its GPL-3.0 license. Most of what makes the food side work comes from them.

Food data comes from [Open Food Facts](https://world.openfoodfacts.org/), available under the [ODbL](https://opendatacommons.org/licenses/odbl/), and from the regional databases listed in [More](#more): USDA FoodData Central; the Indian Food Composition Tables 2017 (Longvah T, Ananthan R, Bhaskarachary K, Venkaiah K, ICMR-National Institute of Nutrition) as digitised by Subhajit Sahu; the Indian Nutrient Databank (Lindsay Jaacks et al.); McCance and Widdowson's Composition of Foods (UK government, Open Government Licence v3.0); the Canadian Nutrient File (Health Canada, 2015); and the Australian Food Composition Database (© Food Standards Australia New Zealand, CC BY 4.0). FSANZ and Health Canada do not endorse this app. Charts use [fl_chart](https://pub.dev/packages/fl_chart).

Habits are a port of [**Loop Habit Tracker**](https://github.com/iSoron/uhabits) by Álinson Santos Xavier and its contributors, GPL-3.0: the way scores, streaks and frequencies are worked out, the look, the charts and the widgets follow it. Their icons are a few glyphs of [Font Awesome Free 5](https://fontawesome.com) (SIL OFL 1.1).

## Disclaimer

> [!WARNING]
> tapIn is not a medical application. The numbers are estimates and food data is not validated, so use it with care. If you have a health condition, are ill, pregnant or breastfeeding, talk to a professional before changing how you eat or train.

## License

[GNU General Public License v3.0](LICENSE).

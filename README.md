# QuickBite — food delivery app (Flutter)

One Flutter app with three roles:

| Role | What they can do |
|---|---|
| **Customer** | Browse restaurants & dishes, search and filter, favourites, saved addresses with **"Use my current location" (GPS)**, single-restaurant cart, promo codes, bill breakdown, cash / UPI / card checkout, **delivery time worked out from the real distance** (and a 12 km delivery range), **live tracking on a real street map** (road route, the rider's live GPS position, distance and time left), order history, reorder, ratings |
| **Restaurant partner** | Create or claim a restaurant (pickup point from GPS or the typed address, re-pin it any time from the dashboard), open/close it, live order queue with new-order alerts, accept / reject / prepare / mark ready, menu editor (add, edit, delete, out-of-stock toggle), daily stats |
| **Delivery partner** | Online/offline toggle, live job board, accept a job, real route map, **shares live GPS with the customer** during the delivery (keeps going while Google Maps is open), **Navigate** (opens Google Maps directions to the restaurant, then the customer's exact pin), confirm pickup, live trip progress, mark delivered, cash-to-collect reminders, earnings history |

### What makes it different (v2.0)

| Feature | What it does |
|---|---|
| **QuickBite AI** ✨ | Type or *say* what you feel like ("spicy veg dinner under ₹300 for 2"), in English, Malayalam or Hindi. Claude picks dishes from restaurants that deliver to you, and one tap fills the cart. Works offline with an on-device matcher when the AI server isn't set up. |
| **Group order & split bill** 👥 | Start a group cart, share the code or a WhatsApp link, and friends add their own dishes live. The host places one order; each person sees their exact share (their dishes plus an equal part of fees and their part of tax) and pays it back by UPI in one tap. |
| **Save food** 🌱 | Restaurants post end-of-day surplus as discounted bags (up to 70% off) with a pickup window. Customers reserve, collect with a pickup code, and see the meals and CO₂ they've saved. |
| **Safe handover** 🔐 | Every delivery has a 4-digit code the customer gives the rider. If nobody answers, the rider leaves the order and takes a photo that the customer sees. |
| **Delivery chat** 💬 | Customer and rider chat with one-tap quick replies ("Leave it at the door", "I've arrived"). |
| **Demand heatmap** 🔥 | Riders see where orders are coming from right now, so they wait near the next job. |

### New in v2.1

| Feature | What it does |
|---|---|
| **AI that remembers you** 🧠 | QuickBite learns from your orders: your usual order for each meal (breakfast, lunch, snacks, dinner), favourite dishes and restaurants. Home shows **"Your usual breakfast?"** with one-tap reorder at today's prices, and QuickBite AI understands "my usual", "the same as last time", "എന്റെ പതിവ് ഓർഡർ" or "हमेशा वाला", by voice too. Set ingredients you avoid (nuts, dairy, gluten, egg, seafood, soy) and the AI never suggests dishes that mention them; menus and checkout warn you. |
| **Eco delivery (batched)** 🌿 | At checkout, pick **Eco delivery**: ₹15 off delivery for up to 8 minutes more. A rider can carry up to 3 eco orders on one trip when the restaurants are within 2.5 km of each other and the detour is under 4 km. Riders see **"On your way · +3 min"** and **Add to your trip** on matching jobs, and a stop-by-stop trip plan with the drops in the shortest order. |
| **Order on WhatsApp** 💬 | Customers chat with the QuickBite bot in any language and share their location once. Claude picks dishes from restaurants that deliver there and replies with a one-tap link that opens the app with the cart filled. The customer signs in, checks the address and pays in the app. |
| **Nutrition tracker** 🥗 | Calories and protein for every dish, cart and order. **Account → Nutrition, goals & allergies** shows this week's meals as a chart, a per-meal calorie goal and a weekly protein goal. Dishes and the cart show whether they fit, and QuickBite AI keeps to the goal. |

The layout follows the [flutter-food-delivery-app-ui](https://github.com/Tarikul711/flutter-food-delivery-app-ui) mock (home, food details, cart, login). The code is new and null-safe, and none of that repo's code or images are reused. The repo has no license.

## Run it (no setup needed)

```bash
flutter pub get
flutter run            # Android/iOS device or emulator
flutter run -d chrome  # or in the browser
```

## Try it

- **Android:** download the latest `QuickBite-v….apk` from this repository's **Releases** page and install it (allow "install unknown apps" when asked).
- **Web:** <https://food-delivery-app-48893.web.app>. Add `?demo` to open straight into the demo: <https://food-delivery-app-48893.web.app/?demo>.

One app, two modes:

| Mode | How to open it | What it does |
|---|---|---|
| **Demo** (for pitches) | Tap **Try the demo** on the sign-in screen | Sample restaurants and one-tap **Customer / Restaurant / Rider** accounts. Data stays on the device, and a built-in restaurant and rider move each order along by themselves (the rider rides the real road route at a speed that matches the distance). The sample restaurants are placed around the customer's delivery address, so the demo works in any city. |
| **Live** | Sign up or sign in with email | Real accounts on Firebase. Orders sync in real time between the customer, restaurant and rider phones, and the customer follows the rider's **real GPS position**. Restaurants only deliver within 12 km by road. |

Switch any time: **Exit demo** on the sign-in screen, or **Account → Data source**.

### Turning on Claude for QuickBite AI

The app never contains the Claude API key. A small Cloudflare Worker (`server/assistant-worker`) holds it and calls Claude (`claude-opus-5-5`, structured output, 20 requests/minute per user):

```powershell
cd server/assistant-worker
npm install
npx wrangler login                          # opens Cloudflare in the browser
npx wrangler secret put ANTHROPIC_API_KEY   # paste your key when asked (hidden)
npx wrangler deploy                         # prints https://quickbite-assistant.<you>.workers.dev
```

Then build the app with `--dart-define=ASSISTANT_URL=https://quickbite-assistant.<you>.workers.dev` (or set the default in `lib/core/config.dart`). Without it, the assistant runs on the phone.

The app also sends a short taste profile with each question (favourite dishes, usual order, veg share, ingredients to avoid, meal calorie goal), worked out on the phone from the customer's own orders.

### Turning on WhatsApp ordering

The same Worker answers WhatsApp at `/whatsapp`. You need a Meta developer account with a WhatsApp Business app (Meta's free test number works to start).

1. In the Meta app dashboard, open **WhatsApp → API Setup**. Note the phone number, and create a permanent access token (a system user token with `whatsapp_business_messaging`).
2. Store the three secrets in the Worker (each command asks for the value; it is never shown):

   ```powershell
   cd server/assistant-worker
   npx wrangler secret put WHATSAPP_TOKEN          # the access token
   npx wrangler secret put WHATSAPP_APP_SECRET     # App settings → Basic → App secret
   npx wrangler secret put WHATSAPP_VERIFY_TOKEN   # any long random text you choose
   npx wrangler deploy
   ```

3. In **WhatsApp → Configuration → Webhook**, set the callback URL to `https://quickbite-assistant.<you>.workers.dev/whatsapp`, enter the same verify token, and subscribe to **messages**.
4. Build the app with `--dart-define=WHATSAPP_NUMBER=<number with country code, digits only>` to show **Order on WhatsApp** on Home.

The bot reads the public catalog (restaurants and dishes) from Firestore, never places orders or takes payment itself, and checks Meta's signature on every webhook call. For 30 days it keeps each customer's last shared location and last few messages in Workers KV, stored under a hash of their number. It can't understand voice notes yet; it asks the customer to type instead.

### Testing live rider GPS (two phones, or a phone and a laptop)

1. **Restaurant** (laptop browser): sign up as *Restaurant partner*, then claim a sample restaurant or create one. Tap **Update** on the dashboard's pickup bar *at the restaurant* to pin it with GPS (customers more than 12 km away can't order).
2. **Customer** (another browser profile or phone): sign up as *Customer*, add an address near the restaurant (**Use my current location** or type it) and place an order.
3. **Restaurant:** accept the order and start preparing.
4. **Rider** (Android phone with the APK): sign up as *Delivery partner*, allow location, and accept the job. The customer's map now shows the rider with a green **LIVE** tag. Ride (or walk) to the restaurant, **Confirm pickup** once it's marked ready, and head to the customer: the rider glides along the map and the minutes count down from the real distance left.

On Android, sharing continues while the rider uses **Navigate** (Google Maps); a "Sharing your live location" notification shows while it runs, and sharing stops by itself when the order is delivered. On a phone browser, keep the QuickBite page open while delivering.

### Suggested pitch walkthrough (about 3 minutes)

0. **Account → Saved addresses → Add new address → Use my current location.** The GPS fills in the street, area and PIN code, so you only add the flat number.

1. **Try the demo → Customer.** Browse, open a dish, add it to the bag, apply `WELCOME50`, and place a cash order.
2. **Track my order.** The restaurant confirms, cooks and hands over, and the rider rides across the map in real time. Rate it when it's delivered.
3. **Account → turn off "Auto-run restaurant & rider"**, sign out, and repeat the order. Then sign in as **Restaurant** to accept, cook and dispatch it, and as **Rider** to accept, pick up and deliver it, and see the earnings.

## Run from source

```bash
flutter pub get
flutter run            # Android/iOS device or emulator
flutter run -d chrome  # or in the browser
```

Build a demo-only app with no Firebase at all: `flutter run --dart-define=DEMO=true`.

In demo mode all data stays on the device and is shared by the three roles. Any password works for demo accounts.

| Demo account | Email |
|---|---|
| Customer | `customer@demo.app` |
| Restaurant (Spice Route) | `restaurant@demo.app` |
| Rider | `rider@demo.app` |

**Auto-run** is on by default in demo mode. A built-in restaurant and rider move each order along by themselves, so the full live-tracking flow plays out in about a minute. To run the flow by hand, turn it off under **Account → Auto-run restaurant & rider**. Then place an order as the customer, sign out, accept and cook it as the restaurant, and deliver it as the rider.

Promo codes: `WELCOME50`, `FLAT75`, `FREEDEL`.

## Firebase (real-time across phones)

The app is connected to the Firebase project **`food-delivery-app-48893`** (Spark/free plan):

| Piece | Setup |
|---|---|
| Apps | Android (`com.hellofood.food_delivery_app`) and Web, in `lib/firebase_options.dart` and `android/app/google-services.json` |
| Authentication | Email/Password enabled (declared in `firebase.json` → `auth`) |
| Cloud Firestore | `(default)` database in **asia-south1 (Mumbai)** |
| Security rules | `firestore.rules`, deployed |

**First run on a fresh project:** sign up as a **Restaurant partner**. On the setup screen, tap **Load** to add the sample catalog (8 restaurants, 48 dishes), then **Manage** one of them or create your own. A restaurant that no partner manages shows as *closed* to customers, because nobody would be there to accept its orders. Then sign up a customer and a rider (use different emails) to run the full flow.

Common commands (run in this folder):

```bash
firebase deploy --only firestore   # after editing firestore.rules or firestore.indexes.json
firebase deploy --only auth        # after changing sign-in providers in firebase.json
flutter build web --release && firebase deploy --only hosting   # publish the web app
flutter build apk --release        # Android APK -> build/app/outputs/flutter-apk/app-release.apk
flutterfire configure --project=food-delivery-app-48893   # add iOS/macOS apps (needs a Mac for iOS)
```

### Testing against local emulators

To try changes without touching live data, run the Firebase emulators (they need Java 21+; Android Studio's bundled `jbr` works) and point the app at them:

```powershell
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
firebase emulators:start --only auth,firestore
flutter run -d chrome --dart-define=EMULATORS=true
```

The emulators use the same `firestore.rules`, and their data is thrown away when they stop.

### Firestore data model

```
users/{uid}          name, email, phone, role, restaurantId, favorites[], addresses[],
                     allergies[], mealCalorieGoal, weeklyProteinGoal
restaurants/{id}     name, cuisines, rating, deliveryMinutes, deliveryFee, ownerId (null = unclaimed) …
foods/{id}           restaurantId, name, price, category, isVeg, isAvailable, isPopular, calories, protein …
orders/{id}          customerId, memberIds[], restaurantId, restaurantOwnerId, riderId, lines[], bill, address,
                     payment, status, statusTimes{}, distanceKm, prepMinutes, travelMinutes,
                     riderProgress (0–1), riderLat, riderLng, riderHeading, riderLocAt, rating,
                     fulfilment (delivery|pickup), handoverCode, handover, proofPhoto,
                     groupId, splits[], dealId, pickupUntil, eco (batched delivery);
                     each line keeps calories and protein
orders/{id}/messages customer <-> rider chat (fromId, fromRole, text, at)
groups/{code}        shared group cart: hostId, members{}, items[], paid{}, hostUpi, status, orderId
deals/{id}           surplus deals: restaurantId, title, price, originalPrice, qtyLeft, pickupFrom/Until
```

Order lifecycle: `placed → accepted → preparing → ready → pickedUp → delivered` (or `cancelled`).

## Project layout

```
lib/
  main.dart                 starts Firebase (if configured) and the AppHost
  app_host.dart             owns the active backend; switches demo <-> live at runtime
  app.dart                  providers + role-based home (RootGate)
  core/                     theme, formatting, shared widgets
  data/                     models, repository interface, demo + Firebase repositories, seed data
  state/                    Session, Catalog, Cart, CustomerNav (provider/ChangeNotifier)
  features/auth/            onboarding, sign in, sign up
  features/customer/        home, search, restaurant, dish, cart/checkout, tracking, orders, addresses
  features/restaurant/      setup, order dashboard, menu editor
  features/rider/           job board, active delivery, earnings
  features/shared/          tracking map, order widgets, profile
firestore.rules             security rules for the model above
firebase.json, .firebaserc  Firebase CLI config (project, Firestore, Auth providers, Hosting, emulators)
tool/make_icons.py          regenerates the launcher icons and favicon (python tool/make_icons.py)
```

## Before going to production

These parts are simulated or stubbed. Each is isolated, so it can be swapped in on its own:

- **Payments.** UPI and card payments are simulated in `cart_page.dart` (`_PaymentSheet`). Integrate Razorpay or Stripe, and confirm payment on a server (e.g. a Cloud Function) before marking orders paid.
- **Rider GPS.** Live mode publishes the rider phone's position to the order (`RiderTracker`: every few seconds while moving, a heartbeat every 20 s), which is roughly 15–20 Firestore writes a minute per active rider. At scale, consider a cheaper channel (Realtime Database) and Android/iOS background-location store review requirements. Demo mode simulates the ride, because one phone can't play customer and rider at once.
- **Map, address and route services.** They're set in `lib/core/config.dart`: OpenStreetMap tiles, Nominatim address lookup and the public OSRM router. All three are free, need no API key, and suit demos and light use, but their usage policies forbid heavy traffic. Before launch, move to a paid provider (Google Maps Platform, Mapbox or MapTiler) by changing those URLs.
- **AI server.** The Worker trusts any caller from an allowed origin, limited to 20 requests a minute per IP. For a public launch, also verify the caller (Firebase App Check or ID tokens) and set a monthly spend limit in the Claude Console.
- **Allergy matching** reads dish names and descriptions, so it is a hint, not a guarantee. For real allergen data, add an ingredients/allergens field to the menu editor and let restaurants fill it in.
- **Batching on the server.** The "fits the trip" check runs in the rider's app. At scale, offer batched jobs from a dispatcher (Cloud Function) instead.
- **Handover codes and splits on the server.** Codes are checked in the app and group shares are computed on the host's phone; a Cloud Function should verify both before you rely on them for payouts.
- **Push notifications.** Add `firebase_messaging` and a Cloud Function that runs on order status changes.
- **Pricing on the server.** Totals are calculated on the client. Recalculate them in a Cloud Function before you trust them.
- **Stricter rules.** Any rider can read all orders, anyone can sign up as a restaurant partner or rider (no approval step), and restaurant owners can edit any field of their orders. Riders can only take an unassigned job and then update its pickup/drop-off status, progress and their own location. Customers can only cancel an unconfirmed order or rate it. Tighten the rest with Cloud Functions-owned status transitions and an admin approval flow.
- **Images.** Dishes show emoji art. `FoodItem.imageUrl` is supported, so add Firebase Storage uploads in the menu editor.
- **Calling.** Call buttons show the number. Add `url_launcher` to dial it.
- **App signing.** The release APK is signed with Flutter's debug key, which is fine for testing. Before publishing to Google Play, create an upload keystore and set up `key.properties`, and change the package name (`com.hellofood.food_delivery_app`) if you want your own. That also means registering the new name in Firebase.

## Tests

```bash
flutter test      # cart maths, promo rules, order serialisation, distance/ETA model, demo area, seed integrity,
                  # batching rules, taste profile, nutrition, allergies, WhatsApp cart links
flutter analyze
```

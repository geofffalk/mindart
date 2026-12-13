# Mind Art AI enhance: server

Three callable Cloud Functions (region `europe-west2`) hold the Gemini key and the
credits. The app never sees the key and can't change credits (Firestore rules deny
all client access).

| Function    | Does                                                         | Cost     |
|-------------|--------------------------------------------------------------|----------|
| `aiCredits` | Returns the balance; a new user gets `FREE_CREDITS` (10)     | free     |
| `aiCreate`  | Drawing (+ voice note, + words, closely/loosely) -> image    | 1 credit |
| `aiTweak`   | Changes any image made earlier, keeping its context          | 1 credit |

A failed generation refunds its credit. No drawing, voice note or words are stored:
`jobs/{id}` keeps only the user id and Gemini's interaction id, so a later tweak can
continue from that image.

How an image is made (Gemini Developer API, Interactions endpoint):
1. With a voice note: the text model (`BRIEF_MODEL`, default `gemini-4-hydrogen`)
   gets drawing + audio + words and writes a short brief. Image models can't take audio.
2. The image model (`IMAGE_MODEL`, default `gemini-nano-banana-3`) gets the drawing and
   the prompt (`src/prompts.ts`): "closely" keeps composition, shapes and colours;
   "loosely" takes the drawing as an indication. The aspect ratio follows the drawing.
3. A tweak sends `previous_interaction_id` plus the instruction.

Prompts live in `src/prompts.ts`; models and the allowance are parameters.

Firebase project: **mindart-visualate** (created 13 Dec 2026; Android and iOS apps
registered, `lib/firebase_options.dart` and both config files written). The app only uses
it in builds made with `--dart-define=AI_ENHANCE=true`. Leave that flag out until the
functions are deployed: without it, release builds hide Enhance.

## Accounts and credits

AI needs a signed-in account: Google, Apple, or an email address that has been verified.
Anonymous accounts are refused.

- **Free accounts** (you and people you choose): in the Firebase console → Firestore, create the
  document `config/free` with an array field `emails` (verified emails, any case) and/or an array
  field `uids` (needed for Apple "Hide my email" accounts: copy the uid from Authentication → Users).
  Free accounts make images without credits; their usage is still logged.
- **Balances** (`users/{uid}`): `trial` (10 free to start), `monthly` (Plus allowance, set on each
  renewal), `topup` (bought packs, never expire), spent in that order. `grant()` in `src/index.ts`
  applies a payment event once per event ID, ready for the RevenueCat webhook.
- **Usage** (`usage/`): one line per image (uid, create/tweak, free, ok, model), for costs.
- **Delete account** (`aiDeleteAccount`): removes the balances, jobs, usage and the sign-in.

## One-time setup

1. `firebase login --reauth` (the stored login has expired), and use a current CLI:
   `npx firebase-tools@latest ...`. The Homebrew one (11.9) is too old for Node 22.
2. Create a Firebase project and put it on the **Blaze** plan (Functions needs it).
   Enable **Anonymous** sign-in (Authentication), **Firestore** (europe-west2) and **App Check**.
3. `npx firebase-tools@latest use --add <project-id>`
4. Get a key from Google AI Studio, then
   `npx firebase-tools@latest functions:secrets:set GEMINI_API_KEY`
5. `npm --prefix functions install && npx firebase-tools@latest deploy --only functions,firestore`
6. In the app folder: `dart pub global activate flutterfire_cli`, then
   `flutterfire configure --project <project-id> --platforms android,ios`.
   This replaces `lib/firebase_options.dart` and adds `google-services.json` and
   `GoogleService-Info.plist`. After that, release builds show the Enhance button.
7. App Check: register Play Integrity (Android, with the Play app-signing SHA-256) and
   App Attest (iOS). Once it works, set `ENFORCE_APP_CHECK=true` in `functions/.env`
   and redeploy, so the functions only answer the real app.

   On iOS, App Attest also needs the **App Attest capability** added to the Runner
   target in Xcode. Without it token fetches fail, and enforcing would block every iOS call.

## Before release

- **Paid-tier key.** Make the Gemini key in a project with billing on. On the free tier,
  Google may use inputs to improve its products: check the current Gemini API terms. These
  are meditation drawings and voice notes.
- **Privacy.** Google keeps each interaction for a while, so tweaks can continue from it.
  Before shipping, update the privacy policy, the App Store privacy labels and the Play
  data-safety form (drawings, voice, text sent to Google Gemini).
- **Reinstalls.** Accounts are anonymous, so a reinstall gets a new free allowance until
  there are real accounts or store purchases.

Optional settings in `functions/.env`: `IMAGE_MODEL`, `BRIEF_MODEL`, `FREE_CREDITS`,
`ENFORCE_APP_CHECK`.

## Local testing

`functions/.secret.local` (`GEMINI_API_KEY=...`) and `functions/.env.local` are git-ignored.

```
npx firebase-tools@latest emulators:start --only functions,firestore,auth --project demo-mindart
```

`npm test` in `functions/` runs the unit tests (response parsing, prompts, aspect ratios).

In the app, debug builds without Firebase options use a local stand-in (it filters the
drawing; no AI). A release build gets it only with `--dart-define=AI_STANDIN=true`.
Never ship that build.

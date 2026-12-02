# AutoDespachante MG

Flutter app for vehicle-service requests in Minas Gerais.

## Local test flow

Clients can request property transfer, first registration, CRLV issuance/printing,
second CRV copy, IPVA and licensing guides, fines, or another service. The form
collects the fields configured for the selected service and accepts document
photos or PDFs. On Android and iOS, on-device OCR reads only the fields allowed
for that service and document type. Customers review and confirm the values
before saving; PDFs require manual entry. The field checklist is an initial
draft and must be checked against current Detran-MG requirements before
production use.

Requests are cached on the device and saved to Cloud Firestore. Attachment
files are uploaded to Firebase Storage under
`solicitacoes/{requestId}/{uid}/`; Firestore stores only their metadata and
Storage paths, not base64 file contents. A request is only reported as sent
after Firestore and Storage writes succeed. Deploy both rulesets before
accepting real customer data:

`solicitacoes_servico/{requestId}` is the canonical Firestore record for each
request. New app versions no longer create duplicate request or process copies
under `dispositivos_usuarios`. Existing legacy documents are not deleted or
migrated automatically.

```shell
firebase deploy --only firestore:rules,storage --project aplicativo-despachante-online
```

## Customer accounts

Customers can browse services and complete the request form before signing in.
When they submit, the app creates a temporary anonymous Firebase session so the
request is protected while the team reviews it. If Anonymous authentication is
disabled in Firebase, the app asks the customer to sign in before submitting.
Account creation/sign-in is requested only after the team authorizes payment.
The customer then verifies by SMS the phone number entered with the request; a
callable Function checks the verified number and transfers ownership of the
request to that account.
Email/password, Google, Facebook, and Apple sign-in are supported.

## Public web app

Every push to `master` builds the Flutter web app and deploys it to GitHub Pages
at `https://tecnologiadigitalitajuba.github.io/despachante_digital/`. Enable
**Settings > Pages > Build and deployment > Source: GitHub Actions** once in
the repository to allow the workflow to publish.

For Firebase Authentication on the Pages site, add
`tecnologiadigitalitajuba.github.io` under **Authentication > Settings >
Authorized domains**. Apple sign-in on web also requires the Apple provider
credentials and Service ID return URL documented below.

Firestore ownership is based on the Firebase Authentication UID, not the
Firebase Cloud Messaging device token. Creating an account from an anonymous
session links the provider to that same UID; returning sign-ins use the UID
already assigned to the account. Device tokens are used only for notifications.
Customers can access only their own profile and requests; staff accounts with
`papel: "despachante"` and admins with the `admin: true` custom claim have full
access.

Enable Anonymous, Phone, Email/Password, Google, Facebook, and Apple under
Firebase Authentication providers. For Apple, configure the Apple Developer
Service ID, Team ID, Key ID, and private key in Firebase Authentication, and add
`https://aplicativo-despachante-online.firebaseapp.com/__/auth/handler` as the
Service ID return URL in Apple Developer. The iOS App ID also needs the Sign in
with Apple capability enabled and its provisioning profile regenerated.
Configure the other OAuth client credentials in Firebase and add the Firebase
OAuth redirect URI to the Facebook Login product settings.
Google sign-in requires the Google provider enabled in Firebase Authentication.
For Android, register the SHA-1 and SHA-256 fingerprints for each signing key
in Firebase Project settings > Your apps > Android app, then download the
updated `google-services.json`. Use `cd android; .\gradlew.bat signingReport`
to view local build fingerprints; add the release key fingerprint too when
using a separately signed release APK. Deploy the `claimServiceRequest`
callable with the other Functions. Provider sign-in and SMS verification
require these project-specific settings before production use.

The app sends a Firebase ID token to the Mercado Pago API when creating a
checkout. The separately hosted API must verify that token with the Firebase
Admin SDK and confirm that the authenticated UID owns the request and that
payment was authorized. The API source is not part of this repository, so
deploy that server-side validation before production payments.

Team members need a Firebase Authentication account and a Firestore document at
`usuarios/{uid}` with `papel: "despachante"` to list requests and authorize
payment. Admin accounts must use the `admin: true` Firebase custom claim.
Create/set these roles only from a trusted admin environment. Customers can
read and change only their own request; payment/process status and staff-only
fields are writable only by team members or trusted server functions.

## Payments

The app sends the generated request protocol to the backend as
`solicitacao_id`; it does not ask the customer to enter a Firestore document ID
or handle Mercado Pago credentials. The backend creates the Mercado Pago
checkout and stores the charge under
`solicitacoes_servico/{protocol}/cobrancas`. The app opens the returned checkout
URL and treats only the Firestore charge status `APPROVED` as paid.

For an Android emulator with the local API running on port 8000, use:

```shell
flutter run --dart-define=API_COBRANCAS_BASE_URL=http://10.0.2.2:8000
```

For a release build, replace the example with the public HTTPS URL of the
deployed API:

```shell
flutter build appbundle --dart-define=API_COBRANCAS_BASE_URL=https://YOUR-API.onrender.com
```

Configure Firestore rules so a signed-in customer can read only the charges
belonging to their request. The backend uses its Admin SDK credentials to write
charge updates; do not make the charge collection publicly writable.

For first-registration services, the app marks a request ready for automatic
DETRAN delivery after the inspection is approved. The scheduled Firebase
Function marks it as delivered at 13:00, Monday through Friday, in the
`America/Sao_Paulo` time zone. If it becomes ready after 13:00, it is processed
on the next weekday. Deploy the
`functions` source with
`firebase deploy --only functions,firestore:rules,storage --project aplicativo-despachante-online`;
scheduled functions require a Blaze-billed Firebase project. The app reflects
the server status when the active order is refreshed or reopened. Configure
Firebase Authentication and Firestore security rules before using real customer
data.

The client app registers for Firebase Cloud Messaging after opening an active
order. Firestore updates that add a new pending note or finalize the process
send a push notification; while the app is open, the update appears as an
in-app banner. For web push, copy the public VAPID key from Firebase Console >
Project settings > Cloud Messaging > Web Push certificates into the GitHub
Actions variable `FCM_VAPID_KEY`. For a local web build, pass it with
`--dart-define=FCM_VAPID_KEY=YOUR_PUBLIC_VAPID_KEY`. Deploy the same Functions
command above and configure FCM for each target platform. Clients must grant
notification permission. Firestore rules must restrict who can write
`clientFcmTokens` and update process status; do not enable unrestricted client
writes in production.

Run with `flutter run` on an Android or iOS device. The native OCR is not
available in the desktop/web builds.

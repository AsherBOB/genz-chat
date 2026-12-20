# GNZ Deployment & Verification Guide

Complete setup steps for GNZ (Flutter + Supabase + E2EE Secret Chats + Twilio Virtual Numbers + WebRTC VoIP + GENESIS AI).

## 01. Link Project & Push Database Migration

Initializes Supabase locally, links your remote project, and executes supabase/migrations/001_gnz_init.sql.

```bash
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase db push
```

## 02. Configure All Edge Function Secrets

Sets billing, Twilio Voice/SMS, FCM HTTP v1, and GENESIS AI secrets (including Render host URL).

```bash
supabase secrets set \
  SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  SUPABASE_SERVICE_ROLE_KEY=YOUR_SERVICE_ROLE_KEY \
  PAYSTACK_SECRET_KEY=sk_live_YOUR_PAYSTACK_SECRET \
  FLUTTERWAVE_SECRET_HASH=YOUR_FLW_SECRET_HASH \
  TWILIO_ACCOUNT_SID=ACXXXXXXXXXXXXXXXXXXXXXXXX \
  TWILIO_AUTH_TOKEN=YOUR_TWILIO_AUTH_TOKEN \
  TWILIO_API_KEY=SKXXXXXXXXXXXXXXXXXXXXXXXX \
  TWILIO_API_SECRET=YOUR_TWILIO_API_SECRET \
  TWILIO_TWIML_APP_SID=APXXXXXXXXXXXXXXXXXXXXXXXX \
  TWILIO_PUSH_CREDENTIAL_SID=CRXXXXXXXXXXXXXXXXXXXXXXXX \
  FCM_SERVICE_ACCOUNT_JSON='{"project_id":"...","client_email":"...","private_key":"..."}' \
  GENESIS_AI_BASE_URL=https://genesis-nnir.onrender.com \
  GENESIS_AI_CHAT_PATH=/api/chat \
  GENESIS_AI_API_KEY=OPTIONAL_GENESIS_BEARER_KEY
```

## 03. Deploy All 11 Supabase Edge Functions

Disables JWT verification strictly on external webhook endpoints (Paystack, Flutterwave, Twilio, warmup).

```bash
# Public webhook & warmup endpoints (--no-verify-jwt)
supabase functions deploy paystack-webhook --no-verify-jwt
supabase functions deploy flutterwave-webhook --no-verify-jwt
supabase functions deploy twilio-sms-webhook --no-verify-jwt
supabase functions deploy twilio-voice-webhook --no-verify-jwt
supabase functions deploy genesis-warmup --no-verify-jwt

# Authenticated user & trigger endpoints
supabase functions deploy provision-number
supabase functions deploy twilio-sms-send
supabase functions deploy twilio-voice-token
supabase functions deploy webrtc-ice-config
supabase functions deploy genesis-chat
supabase functions deploy push-dispatch
```

## 04. Configure Provider Webhook URLs

Paste these endpoints into your Paystack, Flutterwave, and Twilio Console TwiML App settings.

```bash
# Paystack Webhook URL (Dashboard -> Settings -> API Keys & Webhooks)
https://YOUR_PROJECT_REF.supabase.co/functions/v1/paystack-webhook

# Flutterwave Webhook URL (Settings -> Webhooks -> Secret Hash)
https://YOUR_PROJECT_REF.supabase.co/functions/v1/flutterwave-webhook

# Twilio TwiML App Voice Request URL (POST)
https://YOUR_PROJECT_REF.supabase.co/functions/v1/twilio-voice-webhook

# Twilio SMS Webhook URL (auto-attached by provision-number)
https://YOUR_PROJECT_REF.supabase.co/functions/v1/twilio-sms-webhook
```

## 05. Build Release Android APK

Compiles the Flutter Android app with compile-time --dart-define keys and hardware-backed E2EE + VoIP SDK.

```bash
flutter pub get
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_SUPABASE_ANON_KEY \
  --dart-define=PAYSTACK_PUBLIC_KEY=pk_live_YOUR_PAYSTACK_PUBLIC_KEY \
  --dart-define=FLUTTERWAVE_PUBLIC_KEY=FLWPUBK-YOUR_FLW_PUBLIC_KEY
```

## Post-Deploy Verification Checklist
1. Sign up two test Android devices — verify both upload X25519 public keys to `device_identity_keys`.
2. Start a Secret Chat between devices — verify `messages.body` is `NULL` in Supabase Table Editor while `ciphertext_b64`, `nonce_b64`, and `mac_b64` are populated.
3. Confirm Android screenshot blocking is active inside Secret Chat (`FLAG_SECURE`).
4. Trigger a test Paystack `charge.success` webhook with `metadata.user_id` and verify `profiles.tier = 'premium'` and `is_verified = true`.
5. Provision a US/UK/CA Twilio virtual number and confirm inbound/outbound SMS and VoIP calls.
6. Tap the glowing GENESIS AI floating button to verify `https://genesis-nnir.onrender.com/` loads cleanly.

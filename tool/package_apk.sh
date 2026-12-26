#!/usr/bin/env bash
# Builds the release APKs and gives them friendly names.
#
#   tool/package_apk.sh
#   (USDA key: $USDA_API_KEY or ~/.config/fitone/usda_api_key)
#   (Cloud backup: ~/.config/fitone/supabase.env with lines
#      SUPABASE_URL=https://xxxx.supabase.co
#      SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
#      SUPABASE_GOOGLE_LOGIN=true     optional
#      SUPABASE_PHONE_LOGIN=true      optional, needs an SMS provider
#      SUPABASE_EMAIL_CODES=true      optional, needs custom SMTP and the
#                                     code in the email templates
#    without it the app is offline-only, as before)
#
# Output (in build/app/outputs/flutter-apk/):
#   OneFit-Fitness-App-v<version>.apk              most phones (arm64)
#   OneFit-Fitness-App-v<version>-older-phones.apk older 32-bit phones (armeabi-v7a)
# Flutter itself must keep the default app-*-release.apk names while building,
# so the files are copied under the new names afterwards.
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(sed -n 's/^version:[[:space:]]*\([0-9.]*\)+.*/\1/p' pubspec.yaml | head -1)
out=build/app/outputs/flutter-apk

# USDA FoodData Central key, built into the app so every user gets USDA
# search. Read from $USDA_API_KEY or from a private file outside the project
# (never commit a key to the source). Without one, USDA stays off.
usda_key="${USDA_API_KEY:-}"
key_file="${HOME}/.config/fitone/usda_api_key"
if [[ -z "$usda_key" && -r "$key_file" ]]; then
  usda_key=$(tr -d '[:space:]' < "$key_file")
fi
defines=()
if [[ -n "$usda_key" ]]; then
  defines+=("--dart-define=USDA_API_KEY=${usda_key}")
  echo "USDA key: built in (ending ${usda_key: -4})"
else
  echo "USDA key: none (USDA search off unless typed in Settings)"
fi

# Supabase cloud backup. The file is read line by line (never sourced) and
# only SUPABASE_* names are passed on.
cloud_file="${HOME}/.config/fitone/supabase.env"
cloud_url=""
if [[ -r "$cloud_file" ]]; then
  while IFS='=' read -r name value; do
    value="${value%$'\r'}"
    case "$name" in
      SUPABASE_URL|SUPABASE_PUBLISHABLE_KEY|SUPABASE_GOOGLE_LOGIN|SUPABASE_PHONE_LOGIN|SUPABASE_EMAIL_CODES)
        if [[ -n "$value" ]]; then
          defines+=("--dart-define=${name}=${value}")
          [[ "$name" == SUPABASE_URL ]] && cloud_url="$value"
        fi
        ;;
    esac
  done < "$cloud_file"
fi
if [[ -n "$cloud_url" ]]; then
  echo "Cloud backup: on ($cloud_url)"
else
  echo "Cloud backup: off (no $cloud_file)"
fi

flutter build apk --release --split-per-abi "${defines[@]}"

cp "$out/app-arm64-v8a-release.apk"   "$out/OneFit-Fitness-App-v${version}.apk"
cp "$out/app-armeabi-v7a-release.apk" "$out/OneFit-Fitness-App-v${version}-older-phones.apk"
ls -l "$out"/OneFit-Fitness-App-v${version}*.apk

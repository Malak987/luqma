# Android release APK checklist

Use this on a physical Android device after `docs/recovery/FEDORA_RELEASE_COMMANDS.md` has produced a signed, obfuscated release APK. These checks require a physical device and an approved test backend for the flows that submit data.

Do not mark a row passed because the code exists. Mark it only after the action on the device.

| Check | Do this | Pass only if |
| --- | --- | --- |
| Cold startup | Start from recent-apps removal with warm cache, a second time on slow Wi-Fi, and again offline. | Luqma splash draws, the session and address gates remain intact, and a stalled setup shows a retry rather than a permanent blank surface. |
| Resume | Open a menu, the cart, and an active order separately. Press Home and return after 5 seconds, 1 minute, and 5 minutes. Repeat with network loss and restore it. | The same screen, address, and cart remain visible. Visible orders refresh silently. No checkout is sent on resume. Record an occurrence and UTC time if any screen stays gray. |
| Public catalog cache | Warm a category, cuisine, menu, and store cover. Remove the app from Recents and reopen with the network off. | Previously cached public data and images render. Profiles and payment state remain scoped to the signed-in account. |
| Changed catalog images | On staging, add or rename one category and update an image both with a changed URL and the same URL with a changed validator. | Server ordering is retained. A changed URL shows the new image or placeholder. A same-URL change appears after revalidation. |
| Menu category failures | Compare a valid test store with a mock 400 response. | The correct store categories appear, or the category section can be retried independently of products. Capture only the request path, parameter names, and status in logs. |
| Notification time | With automatic timezone set to Cairo, compare a fresh backend notification to its UTC server creation and FCM sent times in foreground, background, and after swiping from Recents. | The tray time corresponds to the right local date, including around midnight. Record which state showed an incorrect date and the redacted UTC timestamps. |
| Auth | Register or log in with a staging account, then log out. | The session ends on logout. A wrong password does not show a token. |
| Token persistence | Log in, force-stop the app, open it again. | The session is still valid without typing the password again. Uninstall clears it. |
| Firebase notifications | Send one staging notification to this install. | It arrives in the foreground and in the background. A production project is not required for this row. |
| Notification deep link | Tap that notification. | The app opens the intended order or screen, not a blank route. |
| Maps | Open a restaurant that has a location. | The map renders and the marker matches the restaurant. |
| Search | Search for a known staging dish in Arabic and in English. | Results match the query. An empty query does not crash. |
| Restaurants and menus | Open home, a category, a restaurant, and a menu item. | Prices and names match staging. Product details come from the menu list. There is no separate product-details request to invent. |
| Cart | Add an item, change quantity, leave the app, return. | The line and quantity match what was added. Quantity cannot be driven past the existing limit. |
| Checkout | Place one cash order with a staging address. | One order is created. The app does not send a client price. Repeating the tap does not create a second order from a retry. |
| InstaPay | Start the InstaPay path with a staging payment. | The app shows the pending payment and does not mark it paid by itself. |
| Network failure | Turn the network off during cart and during checkout, then turn it on. | Cart shows a recoverable error. Checkout does not silently retry into a duplicate order. |
| Restart | Reboot the phone and open the app. | The session and the last staging language are still there. |
| Arabic | Switch to Arabic. | Layout is RTL. Existing labels, buttons, and the visual identity are unchanged. |
| English | Switch to English. | Layout is LTR. The same visual identity remains. |

Capture approved debug logs on Fedora in a separate terminal:

```bash
adb logcat -v threadtime Flutter:D ActivityTaskManager:I Choreographer:I '*:S'
```

Record whether the last startup diagnostic said the framework frame or dependencies were ready. Redact customer identifiers and payload contents before sharing logs. If the developer build is already installed, run one Gradle/Flutter build at a time. The installation above should use the tested APK and an appropriate local signing configuration.

## Do not change while checking

- Application id `com.example.luqma_app`
- Firebase client configuration
- Colors, logos, animations, and other visual identity
- Checkout field names and payment method codes

## What a completed checklist still does not prove

A passed device row is not a backend security test and not a capacity test. Staging load for 1,000 API actions per minute, 1,000 newly started journeys per minute, and 1,000 concurrent customers is still **NOT TESTED**.

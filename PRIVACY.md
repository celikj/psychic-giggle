# Privacy Policy for Steadlock

**Last Updated:** December 12, 2026

Steadlock, formerly called TaskLock ("we", "our", or "us"), is committed to protecting your privacy. This Privacy Policy explains how we collect, use, and safeguard your information when you use our mobile application ("Steadlock" or the "App").

## 1. Information We Collect

### A. Data Stored on Your Device and in Your iCloud
Steadlock is designed to prioritize your privacy. All your core data, including your tasks, habits, dailies, and Screen Time preferences, is **stored locally on your device**. We do not sync this personal data to our servers.

**iCloud Sync.** So that your iPhone and iPad show the same tasks, dailies and habits, the App keeps a copy of them, with their completion history (streaks), in **your own iCloud account**, in the App's private CloudKit database. It is on by default and can be turned off in Settings → Backup & Data → iCloud Sync.
- This copy is stored by Apple under your Apple Account, not by us. We, the developer, cannot read it: CloudKit gives developers no access to the private database of a user. The item contents are stored in CloudKit's encrypted fields, which are end-to-end encrypted when you turn on Advanced Data Protection for iCloud.
- Only your own devices signed in to the same Apple Account receive it. Apple's privacy policy and iCloud terms apply to it.
- What is not synced: the apps you chose to block (Screen Time tokens never leave the device), Screen Time permissions, the blocker's settings and schedules, focus sessions and other settings stay on each device.
- Turning iCloud Sync off stops syncing on that device and keeps its data there; the iCloud copy stays for your other devices. You can delete the App's iCloud data in iOS Settings → [your name] → iCloud → Manage Account Storage.

### B. Screen Time API
Steadlock uses Apple's Screen Time API (FamilyControls, DeviceActivity, and ManagedSettings) to block distracting apps while you have active locking tasks.
- We do not have access to the names, icons, or identities of the apps you choose to block.
- Apple provides us with opaque tokens that we use to enforce the blocks. We never transmit these tokens off your device.

### C. Telemetry and Analytics
To improve Steadlock, we collect usage data (telemetry). This data does not contain your name, email address, the contents of your tasks/habits, or anything you type.
- We track usage events (e.g., "Task Completed", "App Blocked", "Subscription Purchased").
- Each event includes the app version and build number, the iOS major version (e.g., "iOS 18"), and whether the app came from the App Store or a TestFlight beta.
- To understand how usage changes over time, the App keeps a few counters on your device (the week it was installed and how many days it has been used). Only coarse ranges are sent (e.g., "installed in week 49" or "used on 4–7 days"), never the exact install date or the exact number of days.
- Events also say whether you use the free version, a free trial or Premium.
- Events never contain what you type or which apps you block.
- Some events tell us that something went wrong: that the App crashed (only the kind of crash and the App's build number), or that a lock did not turn on or off when it should have.
- We send these events to two analytics services:
  - **Aptabase** receives them anonymously, without any identifier for you or your device. With each event it also receives the App's version, your device's preferred language (e.g., "en-us") and the kind of device (phone, tablet or computer).
  - **PostHog** receives the same events together with a random identifier that RevenueCat creates for each installation of the App, and random installation and session identifiers that the App creates for PostHog (none of them is your Apple ID, name, email, or Apple's advertising or vendor identifier). This lets us see how the App is used over time by the same installation, for example whether people who finish setup keep using the App. PostHog also stores a few coarse facts about that installation: the week it was installed, whether it is free, in a trial or Premium, how first-time setup went, which kind of block came first, and the reason chosen if you close the subscription screen and answer the optional question. PostHog also receives a few technical details: the kind of device (phone, tablet or computer), the major version of the operating system, the time zone and the country or region chosen in the device's settings. It does not receive the device model, the screen size or the language. The App tells PostHog not to work out a location from your IP address, and we configure PostHog not to store the IP address it sees when the App sends data. We store PostHog data in the European Union.
- We do not use this data for advertising, do not sell it, and do not combine it with data from other companies to track you across apps or websites.
- This helps us understand how the App is used and identify bugs or performance issues.

## 2. How We Use Your Information

- **To Provide the Service:** We use your local data and Screen Time permissions strictly to provide the core functionality of the App (blocking apps until tasks are completed).
- **To Improve the App:** Telemetry helps us prioritize new features and fix bugs.
- **To Process Purchases:** If you purchase a premium subscription, payment processing is handled securely by Apple and RevenueCat. We do not have access to your credit card information.

## 3. Data Security
We use industry-standard security measures to protect the limited information we collect. Your core data remains on your device, where it is protected by the security mechanisms of iOS (such as your passcode or Face ID), and, with iCloud Sync on, in your own iCloud account, where it is protected by Apple's iCloud security.

## 4. Third-Party Services
Steadlock utilizes the following third-party services:
- **Apple (App Store, Screen Time & iCloud):** For app distribution, Screen Time API, subscription billing, and iCloud Sync through your own iCloud account (see section 1.A).
- **RevenueCat:** For validating and managing premium subscriptions. RevenueCat identifies each installation with a random identifier it creates. The App also stores a few coarse facts about how the App is used on that identifier (the week it was installed, how first-time setup went, which kind of block came first, how you said you heard about the App if you answer that question, and the reason chosen if you close the subscription screen and answer the optional question), so we can understand which experiences lead to subscriptions. The App also sends RevenueCat an attribution token from Apple's AdServices framework. If you installed the App from an Apple Search Ads ad, Apple tells RevenueCat which campaign led to the install; otherwise there is nothing to attribute. This needs no tracking permission and does not identify you.
- **Aptabase:** For collecting anonymous usage data.
- **PostHog:** For product analytics on usage data linked to the random installation identifier described above (hosted in the European Union).

Please review their respective privacy policies for more details on how they handle your data.

## 5. How Long Data Is Kept, and Deletion

- **On your device and in your iCloud:** until you delete it. Deleting the App removes what is on the device. The iCloud copy is removed in iOS Settings, as described in section 1.A.
- **PostHog:** each usage event is kept for up to 12 months and then deleted in batches. The facts stored about an installation (see section 1.C) stay until we delete them.
- **Aptabase:** each usage event is kept for up to 5 years.
- **RevenueCat:** the record of an installation and its purchases is kept for as long as we use RevenueCat, or until we delete it.

**Asking us to delete your data.** Write to celik@alifirat.xyz. We have no name or email address for you, so we need something that leads to your record:
- **If you bought Premium,** send the order number from Apple's receipt email. With it we can find your installation in RevenueCat and delete that record, and the matching profile and events in PostHog.
- **If you never bought anything,** the App does not show an identifier that you could send us, so in most cases we cannot tell which record is yours. Tell us what you know (the day you installed the App, your country and your iOS version) and we will delete the record if we can identify it with certainty.
- Events in Aptabase carry nothing that leads to a person or a device, so we cannot pick out yours.

Deleting your record does not cancel a subscription. That is done with Apple, in iOS Settings → [your name] → Subscriptions.

## 6. Changes to This Privacy Policy
We may update our Privacy Policy from time to time. We will notify you of any changes by posting the new Privacy Policy on this page and updating the "Last Updated" date.

## 7. Contact Us
If you have any questions or concerns about this Privacy Policy, please contact us at: celik@alifirat.xyz.

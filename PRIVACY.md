# Privacy Policy for Steadlock

**Last Updated:** December 31, 2026

Steadlock, formerly called TaskLock ("we", "our", or "us"), is committed to protecting your privacy. This Privacy Policy explains how we collect, use, and safeguard your information when you use our mobile application ("Steadlock" or the "App").

## 1. Information We Collect

### A. Data Stored on Your Device and in Your iCloud
Steadlock is designed to prioritize your privacy. Your core data, including your tasks, habits, dailies, and Screen Time preferences, is **stored locally on your device**. With iCloud Sync on, a copy of your tasks, habits and dailies is also kept in your own iCloud account, as described below. We never copy this data to servers of our own.

**iCloud Sync.** So that your iPhone and iPad show the same tasks, dailies and habits, the App keeps a copy of them, with their completion history (streaks), in **your own iCloud account**, in the App's private CloudKit database. It is on by default and can be turned off in the App under Backup & Data → iCloud Sync.
- This copy is stored by Apple under your Apple Account, not by us. We, the developer, cannot read it: CloudKit gives developers no access to the private database of a user. The item contents are stored in CloudKit's encrypted fields, which are end-to-end encrypted when you turn on Advanced Data Protection for iCloud.
- Only your own devices signed in to the same Apple Account receive it. Apple's privacy policy and iCloud terms apply to it.
- What is not synced: the apps you chose to block (Screen Time tokens never leave the device), Screen Time permissions, the blocker's settings and schedules, focus sessions and other settings stay on each device.
- Turning iCloud Sync off stops syncing on that device and keeps its data there; the iCloud copy stays for your other devices. You can delete the App's iCloud data in iOS Settings → [your name] → iCloud → Manage Account Storage.

**Your answers during setup.** First-time setup asks about your goals, how many tasks you leave unfinished, what you do, how long you use your phone, your age range and where you heard about the App. The age range (which includes "under 18") is used on your device to work out the screen time projection that setup shows, and it changes nothing else in the App. The App keeps these answers on your device only until setup is finished, so that you can leave and come back. None of them is sent to us, except where you heard about the App (see sections 1.C and 4).

### B. Screen Time API
Steadlock uses Apple's Screen Time API (FamilyControls, DeviceActivity, and ManagedSettings) to block distracting apps while you have active locking tasks.
- We do not have access to the names, icons, or identities of the apps you choose to block.
- Apple provides us with opaque tokens that we use to enforce the blocks. We never transmit these tokens off your device.

**Your calendar, only if you connect it.** The App can keep your chosen apps locked while an event in Apple Calendar runs. If you turn this on, iOS asks for access to your calendar. The App then reads your events of the next seven days on your device, to know when to lock and to show you which events will lock your apps.
- It never changes, adds or deletes an event.
- On your device it stores whether the lock is on, which calendars you chose, when the next locks start and end, and a code for each event you leave out. Titles, places, notes and guests are never stored.
- Nothing from your calendar is sent to us or to anyone else. Usage events (section 1.C) say that the calendar lock was turned on or off and on which screen, whether access was allowed, that you changed which calendars it follows, that an event was left out or taken back, and a range for how many calendars you chose.
- You can turn it off in the App, under Blocks → Calendar lock, or in iOS Settings → Privacy & Security → Calendars.

### C. Telemetry and Analytics
To improve Steadlock, we collect usage data (telemetry). This data does not contain your name, email address, the contents of your tasks/habits, or anything you type.
- This collection starts when you first open the App and is the same for everyone who uses it. The App has no setting that turns it off.
- We track usage events (e.g., "Task Completed", "App Blocked", "Subscription Purchased").
- Each event includes the app version and build number, the iOS major version (e.g., "iOS 18"), and whether the app came from the App Store or a TestFlight beta.
- To understand how usage changes over time, the App keeps a few counters on your device (the week it was installed and how many days it has been used). What is sent is mostly a range (e.g., "installed in week 49" or "used on 4–7 days"). The first days are sent as they are: 0, 1 or 2 days since the install, and 1, 2 or 3 days of use. Each event also carries the time it happened. The App does not send the install date itself, but it can be worked out from an event of the first days.
- Events also say whether you use the free version, a free trial or Premium.
- Events never contain what you type or which apps you block.
- Some events tell us that something went wrong: that the App crashed (only the kind of crash and the number of the build that crashed, which iOS hands to the App), that iOS refused to schedule a lock or that a lock did not turn on or off when it should have, that iCloud Sync failed (only the kind of failure and Apple's error code), or that saved data could not be read or a backup could not be restored. These events never contain your items or a record of what you were doing.
- We send these events to two analytics services:
  - **Aptabase** receives them without any lasting identifier for you or your device. With each event it also receives the App's version, your device's preferred language (e.g., "en-us"), the kind of device (phone, tablet or computer) and a random session number that the App replaces after an hour without activity. Like any server, Aptabase sees the IP address of the connection. By its published server code, it uses the address to work out a country and region, and to make a code that tells apart the devices of one day; the code is made with a key that changes every day. We store Aptabase data in the United States.
  - **PostHog** receives the same events together with a random identifier that RevenueCat creates for each installation of the App, and random installation and session identifiers that the App creates for PostHog (none of them is your Apple ID, name, email, or Apple's advertising or vendor identifier). This lets us see how the App is used over time by the same installation, for example whether people who finish setup keep using the App. PostHog also stores a few coarse facts about that installation: the week it was installed, whether it is free, in a trial or Premium, whether a free plan is offered to it, how first-time setup went, which kind of block came first, where you heard about the App if you answer that question during setup, and the reason chosen if you close the subscription screen and answer the optional question. PostHog also receives a few technical details: the kind of device (phone, tablet or computer), the major version of the operating system, the time zone and the country or region chosen in the device's settings. It does not receive the device model, the screen size or the language. The App tells PostHog not to work out a location from your IP address, and we configure PostHog not to store the IP address it sees when the App sends data. We store PostHog data in the European Union.
- **Feedback questions and notifications.** We may choose installations by how the App is used (for example, people who finished setup) and show them a short question in the App or send them a notification asking for feedback. To do this, the App asks PostHog each time you open it, using the random identifier above, whether there is a question for this installation. If you answer, it sends the answer you tap. If you add a note, it is sent by your own mail app, not through PostHog. If you allow notifications, PostHog also stores the push token Apple issues for the App on your device, so that the notification can be delivered. You can turn notifications off at any time in iOS Settings; the App removes the token the next time you open it.
- We do not use this data for advertising, do not sell it, and do not combine it with data from other companies to track you across apps or websites. Counting installs from our ads is separate and is described in section 1.D.
- This helps us understand how the App is used and identify bugs or performance issues.

### D. Counting Installs From Our Ads
We may advertise the App on TikTok, on Meta's services (Facebook and Instagram) and in ChatGPT. To learn which ads work, versions of the App that measure ads do two things. Neither ever includes your tasks, habits or dailies, the apps you block, your blocks, your Screen Time data or your answers during setup.

**With your permission only.** Within the first week after you install the App, iOS may ask whether the App may track you. If you choose "Ask App Not to Track", nothing in this part is sent, and the App works the same. If you choose "Allow", the App sends the following to **Tenjin**, a company that measures ads for us:
- Apple's advertising identifier and vendor identifier for your device, and a random identifier that the App makes for this purpose.
- That the App was installed and, when they happen, that you finished setup, started a free trial or bought Premium. For a purchase, also which Premium plan it was, its price and the currency. No payment details are sent: the App never has them.
- The App's identifier, your iOS version and your answer to iOS's question. Like any server, Tenjin sees the IP address of the connection.

Tenjin passes this on to **Meta**, **TikTok** and **OpenAI** (the company behind ChatGPT), also when no ad was involved, so that they can check whether one of our ads led to the install, count it and show our ads to people more likely to be interested. This is tracking in Apple's sense: they can combine it with what they already know about your device. You can change your answer at any time in iOS Settings → Privacy & Security → Tracking; the App then stops sending.

**Without any identifier.** The App tells iOS how far a new installation got: installed, setup finished, trial started or Premium bought. If one of our ads led to the install, iOS itself sends the ad network a delayed report that does not identify you or your device. We receive only totals. This uses Apple's SKAdNetwork and AdAttributionKit and needs no permission.

## 2. How We Use Your Information

- **To Provide the Service:** We use your local data and Screen Time permissions strictly to provide the core functionality of the App (blocking apps until tasks are completed).
- **To Improve the App:** Telemetry helps us prioritize new features and fix bugs.
- **To Measure Our Ads:** If you allow it, we use the data described in section 1.D to see which ads lead to installs and purchases.
- **To Process Purchases:** If you purchase a premium subscription, payment processing is handled securely by Apple and RevenueCat. We do not have access to your credit card information.

## 3. Data Security
We use industry-standard security measures to protect the limited information we collect. Your core data remains on your device, where it is protected by the security mechanisms of iOS (such as your passcode or Face ID), and, with iCloud Sync on, in your own iCloud account, where it is protected by Apple's iCloud security.

## 4. Third-Party Services
Steadlock utilizes the following third-party services:
- **Apple (App Store, Screen Time & iCloud):** For app distribution, Screen Time API, subscription billing, and iCloud Sync through your own iCloud account (see section 1.A).
- **RevenueCat:** For validating and managing premium subscriptions. RevenueCat identifies each installation with a random identifier it creates. With its requests, RevenueCat's software also sends Apple's vendor identifier for your device when iOS provides one (an identifier that is the same for all apps of one developer on a device, not the advertising identifier), the device model, the operating system version, the App's version, your preferred languages, your App Store country or region, and how the App was installed. The App also stores a few coarse facts about how the App is used on that identifier (the week it was installed, whether a free plan is offered to it, how first-time setup went, which kind of block came first, how you said you heard about the App if you answer that question, and the reason chosen if you close the subscription screen and answer the optional question), so we can understand which experiences lead to subscriptions. The App also sends RevenueCat an attribution token from Apple's AdServices framework. If you installed the App from an Apple Search Ads ad, Apple tells RevenueCat which campaign led to the install; otherwise there is nothing to attribute. This needs no tracking permission and does not identify you. RevenueCat does not pass your data on to PostHog for us: we have not turned on that connection. What links the two is that the App gives PostHog the same random identifier.
- **Aptabase:** For collecting usage data without a lasting identifier (hosted in the United States).
- **PostHog:** For product analytics on usage data linked to the random installation identifier described above (hosted in the European Union).
- **Tenjin, Meta, TikTok and OpenAI:** For counting installs and purchases from our ads, only if you allow tracking (see section 1.D). Tenjin stores its data in the United States. The App contains no software from Meta, TikTok or OpenAI.

Please review their respective privacy policies for more details on how they handle your data.

## 5. How Long Data Is Kept, and Deletion

- **On your device and in your iCloud:** until you delete it. Deleting the App removes what is on the device. The iCloud copy is removed in iOS Settings, as described in section 1.A.
- **PostHog:** each usage event is kept for up to 12 months and then deleted in batches. The facts stored about an installation (see section 1.C) stay until we delete them.
- **Aptabase:** each usage event is kept for up to 5 years.
- **Tenjin:** each event is kept for up to 180 days, and the record of which ad led to an install for up to 24 months. Meta, TikTok and OpenAI keep what they receive under their own policies.
- **RevenueCat:** the record of an installation and its purchases is kept for as long as we use RevenueCat, or until we delete it.

**Asking us to delete your data.** Write to celik@alifirat.xyz. We have no name or email address for you, so we need something that leads to your record:
- **If you bought Premium,** send the order number from Apple's receipt email. With it we can find your installation in RevenueCat and delete that record, and the matching profile and events in PostHog.
- **If you never bought anything,** the App does not show an identifier that you could send us, so in most cases we cannot tell which record is yours. Tell us what you know (the day you installed the App, your country and your iOS version) and we will delete the record if we can identify it with certainty.
- **If you allowed tracking,** say so and tell us the day you installed the App and your country. The App does not show the identifiers that Tenjin holds, so we will ask Tenjin to delete the record if we can identify it with certainty.
- Events in Aptabase carry nothing that leads to a person or a device, so we cannot pick out yours.

Deleting your record does not cancel a subscription. That is done with Apple, in iOS Settings → [your name] → Subscriptions.

## 6. Changes to This Privacy Policy
We may update our Privacy Policy from time to time. We will notify you of any changes by posting the new Privacy Policy on this page and updating the "Last Updated" date.

## 7. Contact Us
If you have any questions or concerns about this Privacy Policy, please contact us at: celik@alifirat.xyz.

# App Privacy answers

App Store Connect → App Privacy → Get Started → "Yes, we collect data from
this app". Nothing is used for tracking or advertising.

| Data type | Purpose | Linked to the user | What it is |
| --- | --- | --- | --- |
| Contact Info → Email Address | App Functionality | **Yes** | "Already Pro on the web?": the code is mailed to it |
| User Content → Other User Content | App Functionality | No | Anonymized excerpts, questions and reply drafts for the cloud AI, which the AI provider may keep for a limited time against abuse. Share links: the story is stored encrypted, only the link holds the key; its preview picture is stored too |
| Purchases → Purchase History | App Functionality, Analytics | No | The App Store transaction proves Pro to our server; purchase events in Firebase |
| Identifiers → Device ID | Analytics | No | Firebase's id for this installation; not the advertising ID |
| Usage Data → Product Interaction | Analytics | No | Screens and features used |
| Location → Coarse Location | Analytics | No | Firebase works out the rough region from the IP address; the app never asks for the location |

Everything else: not collected. Chats themselves stay on the device.

Sources: `App/Core/Cloud/`, `App/Core/Telemetry.swift`,
[Google on what Analytics collects](https://support.google.com/analytics/answer/10285841).
Update this table together with the privacy policy when the app sends something new.

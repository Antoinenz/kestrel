# Privacy

What Kestrel sends to its developer's server, and who can read it. Last changed 29 December 2026.

The browser has no usage statistics and reports nothing by itself. It asks GitHub whether there is a new version. The rest is normal browsing: sites you visit see you, your search engine gets what you type if suggestions are on, and WebKit's warning about fraudulent sites is run by Apple.

## Chrome extensions

On the Chrome Web Store's own pages, the browser tells Google that it is Chrome, so that its button works. For extensions added from there, it asks Google for newer versions every few hours. Google gets their ids and versions, and your IP address, without cookies. If you have added none, nothing is asked.

## Sync

Only if you make an account. The server is run by Kestrel's developer, in New Zealand.

| It keeps | Who can read it |
| --- | --- |
| Your bookmarks, and your history of the last 90 days | Only you. They are encrypted on your Mac with keys the server never gets |
| Your email address, to send you codes | The server's owner. It is encrypted in the database, with a key that is not in the backups |
| For each signed-in Mac: its name, and the days it was added and last used | The name only you. The days also the server's owner |
| What signs you in. Your password itself never leaves your Mac | Nobody can read a password from it. A weak password can still be guessed by someone who took over the server |
| If you ask for codes as well: the secret behind them | The server's owner |

The server can also see how many records you have, their rough size and when they change. Your IP address is used to slow down password guessing. It is held in memory only and not logged.

## Problem reports

Sent only when you press Send, and you can read all of the text first. A report is encrypted so that only the developer can open it. It has what you wrote and the pictures you added, and, unless you turn them off: the versions of the app and macOS, the Mac's model, how many windows and tabs are open, what you clicked last (no names or addresses), the last crash, your extensions and errors from the app's log. An email address is only in it if you type one. Reports stay on the server until they are cleared out by hand.

## Others involved

- **Cloudflare** carries the traffic to the server and sends its emails. It sees your email address, your IP address and the encrypted records, which it cannot open.
- **GitHub** has the downloads and updates, under [its own rules](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).
- **Backups** of the database are encrypted and kept with Cloudflare.

Nothing is sold or given to anyone else, and there are no ads.

## Deleting

**Settings > Sync > Delete Account** removes all of your data from the server at once. Encrypted backups hold a copy for up to 12 months, then it is gone. Your bookmarks and history stay on your Macs. Accounts that are no longer used are not deleted by themselves.

## Your rights

Under New Zealand's Privacy Act 2020 you can ask what is kept about you, and have it corrected or deleted. Use **Help > Report a Problem** with your email address, or [open an issue](https://github.com/Antoinenz/kestrel/issues) (issues are public, so put nothing private in one). If something leaks that could seriously harm you, you and the Privacy Commissioner will be told.

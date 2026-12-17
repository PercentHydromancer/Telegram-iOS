# DwelGram for iOS

Unofficial Telegram client based on the upstream iOS source. This branch is a development starting point, not a built application. Preserve upstream license notices. Use an original DwelGram icon and clearly identify the client as unofficial. The existing independent DwelGram web service is not connected to this native client.

## Build prerequisites

Consult versions.json for required Xcode and macOS versions. Clone recursively on a compatible Mac. Copy build-system/dwelgram-development.example.json to a local configuration outside version control and supply your own Telegram API credentials and Apple development team ID. Follow the upstream README to generate the Xcode project using that configuration. Configure signing locally; do not commit credentials or certificates. Branding, device testing and distribution are pending.

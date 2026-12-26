# Big Videos

Big Videos is an iOS app that finds the largest videos in your photo library, so you can review them, gather them into an album, or delete them to free up space.

Search by file size and date, see each video's size, name, date and albums, then add the results to an album in the Photos app or delete the ones you don't need. Everything happens on your device.

<p align="center">
  <img src="docs/screenshot.png" alt="Two iPhone screens: Big Videos searching for videos 500 MB or larger, and adding 18 videos to the Big Videos album" width="600">
</p>

*Elvee is the project's code name, which is why the Xcode project and target are called Elvee.*

## Requirements

- iOS 18.0 or later, on iPhone or iPad
- Xcode 27.2 or later to build. The project uses Xcode 27's project format (`project.xcproj`) and was developed with Xcode 27.3.

## Building

1. Open `Elvee.xcodeproj` in Xcode.
2. Choose the **Elvee-iOS** scheme and a simulator or device.
3. Build and run.

To run on a device, select the **Elvee-iOS** target, then under **Signing & Capabilities** choose your own team and, if needed, change the bundle identifier (`com.sleekible.BigVideos`).

## Privacy

Big Videos asks for access to your photo library so it can find and organize your videos. It doesn't collect any data or send anything off your device. If a video is stored in iCloud, the Photos framework may download it from iCloud to play it or show its thumbnail.

## Known limitations

- **Opening a video in Photos.** iOS has no public way for apps to open the Photos app at a specific video. As a workaround, add the video to an album, then open that album in Photos.
- **File sizes.** iOS has no public API for a video's file size. The app reads the `fileSize` value of each of the video's resources, which is widely used but not officially documented. The size shown includes the original and any edited version, so it reflects the storage the video actually uses.
- **Shared album videos.** Videos in shared albums that other people own can be included in searches and watched, but iOS doesn't allow adding them to your albums or deleting them. The app marks them in the results and doesn't let you select them.
- **Playback.** A video in a format the device can't play shows an error instead of playing.

## License

Big Videos is released under the MIT License. See [LICENSE](LICENSE).

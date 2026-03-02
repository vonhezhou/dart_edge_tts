<!-- 
This README describes the package. If you publish this package to pub.dev,
this README's contents appear on the landing page for your package.

For information about how to write a good package README, see the guide for
[writing package pages](https://dart.dev/tools/pub/writing-package-pages). 

For general information about developing packages, see the Dart guide for
[creating packages](https://dart.dev/guides/libraries/create-packages)
and the Flutter guide for
[developing packages and plugins](https://flutter.dev/to/develop-packages). 
-->

**IMPORTANT** around December 1, 2025, Microsoft made breaking changes to the underlying API/protocol used by the Edge TTS "Read Aloud" feature.
In short, this package no longer works, use [Azure AI Speech SDK](https://learn.microsoft.com/en-us/azure/ai-services/speech-service/rest-text-to-speech) instead

A Dart port of [edge-tts](https://github.com/rany2/edge-tts) that allows you to use Microsoft Edge's online text-to-speech service from your Dart/Flutter applications.

**This package is for non-commercial use only.** It uses Microsoft's TTS service that was designed to provide the "Read Aloud" functionality for Microsoft Edge browser. Using this service in commercial applications may violate Microsoft's terms of service. Please consider this restriction before using this package in any commercial project

## Features

- Text-to-speech using Microsoft Edge's TTS engine.

## Usage

TODO: Include short and useful examples for package users. Add longer examples
to `/example` folder.

```dart
const like = 'sample';
```

# Third-party notices

GlanceDict is MIT licensed (see [LICENSE](LICENSE)). It bundles or links the components below, each
under its own license. Nothing here changes those licenses.

| Component | Where it is used | License | Copyright |
|---|---|---|---|
| [ECDICT](https://github.com/skywind3000/ECDICT) | `GlanceDict/Resources/ecdict.sqlite`, a trimmed subset built by `tools/build_ecdict.py` | MIT | skywind3000 and ECDICT contributors |
| [Sparkle](https://github.com/sparkle-project/Sparkle) 2.x | In-app updates on the Mac | MIT | The Sparkle Project and its contributors |
| [Newsreader](https://github.com/productiontype/Newsreader) | Serif text in the Mac app and on the site; `GlanceDict/Resources/Fonts/OFL.txt`, `website/assets/fonts/OFL.txt` | SIL Open Font License 1.1 | The Newsreader Project Authors |
| [Sparkle](https://sparkle-project.org/) update feed helpers | `tools/appcast.sh` | MIT | The Sparkle Project |
| Background photograph | Marketing images and the website | [Unsplash License](https://unsplash.com/license) | Alexander Lunyov, [@lunyov](https://unsplash.com/@lunyov) |

## ECDICT — MIT

The bundled `ecdict.sqlite` is a trimmed subset: entries with a Chinese translation that appear in
the BNC or contemporary frequency lists, plus their inflected forms. It is not the complete upstream
database. Rebuild it with:

```sh
python3 -I tools/build_ecdict.py ecdict.csv GlanceDict/Resources/ecdict.sqlite 60000
```

```
MIT License

Copyright (c) 2017 skywind3000

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Sparkle — MIT

Sparkle is a Swift Package Manager dependency and is not vendored in this repository. Its full
license text, including the current copyright lines, is at
<https://github.com/sparkle-project/Sparkle/blob/2.x/LICENSE>. It is the MIT license, reproduced
below for reference.

```
MIT License

Copyright (c) the Sparkle Project contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Fonts — SIL Open Font License 1.1

Newsreader is OFL 1.1 and the complete license text ships next to it, as the license requires:
`GlanceDict/Resources/Fonts/OFL.txt` and `website/assets/fonts/OFL.txt`.

## Services the app talks to

These are not distributed with the source code, and their own terms apply to the requests the app
makes:

- **Youdao** (`dict.youdao.com`) for online entries, examples and sentence translation. The app uses
  the public web endpoints without a key; they are not an official API and their terms govern your
  use of them.
- **macOS dictionaries** through Apple's Dictionary Services, reading the dictionaries already
  licensed and installed on your Mac.
- **iCloud** for sync, using the user's own private database.
- **AnkiConnect** at `127.0.0.1:8765`, and **flomo** at an endpoint the user supplies, only when the
  user exports to them.

No dictionary content from Youdao or Oxford is stored in this repository or in the app bundle.

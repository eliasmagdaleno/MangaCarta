# The rotating cover's book

`build_book.py` builds the manga volume shown when a reader taps a cover. It needs
[Blender](https://www.blender.org) (made with 5.3.1). From the repository root:

```sh
blender --background --factory-startup --python-exit-code 1 \
  --python scripts/cover-model/build_book.py -- \
  --blend scripts/cover-model/CoverBook.blend --usd Etoki/Models/CoverBook.usdz
```

`CoverBook.blend` is for looking at the model; edit the script instead, or the next run undoes
your change. The sizes are at the top of the script, in millimeters. The app sets the colors and
light (`CoverBookModel`) and prints the jacket (`CoverJacket`), so those need no Blender.

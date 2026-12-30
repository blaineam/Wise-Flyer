# Look packs: the drawings

`python3 build.py [preview folder]` draws every bird, pipe, map, particle and card and writes
`WiseFlyer/src/Shop/Looks.xcassets`. It needs `skia-python`, `numpy` and `pillow`.

- `birds.py`: three wing poses per bird, 49 x 48, played in the original owl's order. Owl colors repaint the original.
- `maps.py`: still sky, three layers that repeat without a seam, floor (always 108 tall).
- `pipes.py`: 52 x 568, the same rectangle as the original pipe, so no look changes what can be hit.
- `build.py`: writes the assets and the cards for the shop.

To add a pack: draw it, list it in the dictionary at the end of its file, run `build.py`, add it to
`LookCatalog.swift` with a product id, and create that product in App Store Connect. Owners of everything get it by themselves.

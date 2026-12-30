# blood_qr

QR Code (Model 2) encoder for Blood: builds a QR symbol from input text, applies
Reed-Solomon error correction, and emits the module matrix.

## Install

```
blood pkg add github:SamiAhmed7777/blood_qr@v0.1.0
```

## API

- `encode(text) -> QrCode` (or equivalent entry point in lib.blood)

## Does not do yet

Encoding only (no decoding); limited to a single version/ecc level; no SVG/PNG rendering.
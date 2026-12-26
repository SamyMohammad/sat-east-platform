# libmdk license (the native SDK that `fvp` loads)

Source: the "License" section of the official MDK SDK README,
<https://github.com/wang-bin/mdk-sdk/blob/master/README.md>
(raw: <https://raw.githubusercontent.com/wang-bin/mdk-sdk/master/README.md>).
Retrieved: 2026-12-26. Quoted unchanged:

> ## License
>
> - Free for opensource projects, QtAV donors and contributors: you can acquire a key from me. Can be commercial software
> - Free for [Flutter](https://pub.dev/packages/fvp) users. A key is already included. Can be commercial softwares.
> - Free for other non-commercial users: you can acquire a key from me.
> - Commercial license for other users: a key for an app for a single platform or multiple platforms.
> - Other users without a key: make sure your sdk is updated, otherwise you may see an QR image in the last frame.
>
> License key generator and validator is [open source](https://github.com/wang-bin/appkey)

The README bundled inside the archive we pin ends with:
"Copyright (c) 2016-2025 WangBin(the author of QtAV) <wbsecg1 at gmail.com>
Free for opensource softwares, non-commercial softwares, flutter, QtAV donors and contributors."

This file records what the vendor says. It is not legal advice and makes no claim
about any store policy.

## Notices still owed in the Windows package (story W5)

The SDK bundles other libraries as separate DLLs in the app folder:

- `ffmpeg-*.dll` (FFmpeg) and `libass.dll` (libass).

Their own licence texts and notices must be added to the Windows package
(about box or a `licenses` file) before release. The upstream MDK README says which
FFmpeg build the SDK uses; read it again for the pinned archive.

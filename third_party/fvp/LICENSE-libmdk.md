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

## Notices in the Windows package (story W5)

The SDK bundles other libraries as separate DLLs in the app folder:

- `ffmpeg-9.dll` (FFmpeg build `e061d2c`, licensed under LGPL version 2.1 or later).
- `libass.dll` (libass) is not shipped. `apps/client/windows/CMakeLists.txt` leaves it out, because the course video has no styled subtitles.

The Windows package includes the FFmpeg and libmdk licence texts. The app shows them under My account, "Open-source licences" (Windows only).

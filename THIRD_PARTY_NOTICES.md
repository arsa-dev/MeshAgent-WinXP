# Third-party notices

The binaries published in Releases are built from the following components.

| Component | Use | License |
|---|---|---|
| [MeshAgent](https://github.com/Ylianst/MeshAgent) (Intel Corporation and contributors) | The agent itself, modified by the patches in `patches/` | Apache License 2.0 |
| [Duktape](https://duktape.org/) (included in MeshAgent) | JavaScript engine | MIT |
| OpenSSL 1.1.1 (static libraries included in MeshAgent) | TLS and cryptography | OpenSSL License / SSLeay License |
| libjpeg-turbo (included in MeshAgent) | Remote desktop image compression | IJG License, Modified BSD License, zlib License |
| [YY-Thunks](https://github.com/Chuyu-Team/YY-Thunks) (Chuyu-Team) | Implementations of Windows Vista+ APIs on Windows XP | MIT |
| Microsoft Visual C++ runtime (static) | C runtime | Microsoft Visual Studio license terms (redistributable) |

## Changes to MeshAgent

As required by section 4 of the Apache License 2.0: the files changed from upstream MeshAgent are
`microstack/ILibParsers.c`, `microscript/ILibDuktape_ScriptContainer.c`, `meshcore/agentcore.c` and
`microscript/ILibDuktape_GenericMarshal.c` (see `patches/`), and `src/xpfallback.c` is added to the build.
The build settings are in `build/xp.props`.

## YY-Thunks license

```
MIT License

Copyright (c) 2018 Chuyu-Team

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

## OpenSSL

This product includes software developed by the OpenSSL Project for use in the OpenSSL Toolkit
(http://www.openssl.org/), and cryptographic software written by Eric Young (eay@cryptsoft.com).
The full OpenSSL 1.1.1 license text is at https://www.openssl.org/source/license-openssl-ssleay.txt

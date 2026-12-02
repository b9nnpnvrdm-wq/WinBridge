# Windows API interoperability

[REA](https://github.com/morluto/rea) is a development tool that can inspect
programs and record evidence about how they behave. For WinBridge, start
with Microsoft's API documentation and run a small program we wrote on
Windows and on the candidate compatibility engine. Record the exact inputs,
return codes and results. Use that behavior to write or select a compatible
implementation, then run the same program again. This workflow lives in the
repository and requires no REA installation.

## Windows components and licensing

- Keep files taken from Windows installations, such as `ntdll.dll` and
  `kernel32.dll`, out of WinBridge releases. A Windows license provides rights
  under its own terms. Specific distribution rights are needed to ship files
  separately. Core DLLs also depend on other parts of Windows, including
  services and kernel behavior. [Microsoft's Windows 11 license terms](https://www.microsoft.com/content/dam/microsoft/usetm/documents/windows/11/oem-%28pre-installed%29/UseTerms_OEM_Windows_11_English.pdf)
- Some Microsoft runtimes have explicit distribution terms. Microsoft's
  Visual C++ downloads and the applicable Visual Studio REDIST list explain
  who may redistribute each package. Users can obtain applicable installers
  from the vendor and run them in the affected app's profile. Verify the
  terms for the specific component before adding it to a release.
  [Microsoft redistribution guidance](https://learn.microsoft.com/cpp/windows/redistributing-visual-cpp-files)
  · [Official Visual C++ installers](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist)
- Where UK law applies, section 50BA covers observation, study and testing
  by lawful users during acts they are entitled to perform. Section 50B has
  a narrower exception for necessary decompilation to achieve independent
  interoperability, subject to conditions including availability, use and
  sharing of the information. A component's redistribution rights are a
  separate question. [Section 50BA](https://www.legislation.gov.uk/ukpga/1988/48/section/50BA)
  · [Section 50B](https://www.legislation.gov.uk/ukpga/1988/48/section/50B)

## Check an API before replacing it

The Windows API workflow builds and runs a single probe EXE on a Windows
runner. It runs that same EXE under the selected released WinBridge engine
in a disposable environment on Apple Silicon. The EXE calls documented APIs
and uses Windows SDK import libraries to link. Its source and build command
are in this repository. The build links without the Microsoft C runtime.

| Check | Evidence in the report |
|---|---|
| BCrypt SHA-256 | Status and whether the digest for `abc` matches the known result. |
| Schannel TLS 1.2 client setup | Credential and context status and whether the first token is a TLS ClientHello. The probe makes no network connection. |

On Windows Server 2025 and the WinBridge 0.5.1 preview, BCrypt returned the
same correct digest. Windows acquired Schannel credentials and returned
`SEC_I_CONTINUE_NEEDED` with a ClientHello. WinBridge returned `0x80090305`
(`SEC_E_SECPKG_NOT_FOUND`) while acquiring credentials. Its runtime log
also reported that Schannel support was unavailable.
[Recorded comparison](https://github.com/b9nnpnvrdm-wq/WinBridge/actions/runs/46911534106)

The Schannel check tests handshake initialization. A successful result still
leaves peer authentication, certificate validation and a full connection to
test. Diagnosing Steam requires a separate trace of its startup.
[Microsoft Schannel credentials](https://learn.microsoft.com/windows/win32/secauthn/obtaining-schannel-credentials)
· [Microsoft Schannel security contexts](https://learn.microsoft.com/windows/win32/secauthn/initializesecuritycontext--schannel)

Download the two JSON reports from the workflow and compare them locally:

```sh
python3 -m winbridge compare-api windows.json winbridge.json
```

## Replace one part at a time

WinBridge already supports per-profile DLL selection for applications. A
compatible DLL you have permission to use can be imported in the relevant
profile and tested against its bundled counterpart. An override controls
which implementation receives an app's calls. Validate the chosen API on
the same architecture and record both the focused test and the actual app
result before enabling the override for other profiles.

For the bundled engine, the next TLS step is to build Wine with a relocatable
Schannel backend and repeat the offline probe, then verify an actual HTTPS
connection including certificate validation. For graphics, a compatible
DXMT build can take over Direct3D 10 and 11 translation into Metal. DXMT
requires matching interfaces in Wine's macOS driver. WinBridge still needs
an execution backend for the Windows loader, process, registry and other
system APIs. These are separate from the graphics implementation.
[DXMT runtime requirements](https://github.com/3Shain/dxmt/wiki/Device-System-Runtime-Specifications)

The workflow also evaluates [WIE](https://github.com/wie-project/wie), an
experimental LGPL-3.0 engine that translates x86-64 Windows code and handles
some Win32 calls directly on Apple Silicon. The source-owned timer program
checks `QueryPerformanceFrequency` and `QueryPerformanceCounter`, writes to
standard output and returns a known exit code. WIE's published release is
checksum-pinned for this test and stays outside the WinBridge app bundle.
WIE 0.1.0 passed the timer, console output and exit-status checks on Apple
Silicon. Steam needs features beyond this test, including networking and
child processes. WIE's support for those APIs remains limited.
[Recorded engine test](https://github.com/b9nnpnvrdm-wq/WinBridge/actions/runs/46915602074)
· [WIE capabilities and gaps](https://github.com/wie-project/wie/blob/main/docs/status.md)

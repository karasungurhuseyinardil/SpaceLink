# Virtual display driver, bundled

Shipped with SpaceLink Host (copied to its `drivers` folder) so the driver installs without internet access. `Assets/virtual-display.ps1` uses these files, checks each against the SHA-256 below in its own elevated folder, and downloads them only when missing.

| File | Source | SHA-256 | License |
|---|---|---|---|
| `VirtualDisplayDriver-x86.Driver.Only.zip` | [VirtualDrivers/Virtual-Display-Driver 25.7.23](https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/tag/25.7.23), unchanged. Despite the name, the x64 driver (`MttVDD.inf`, `MttVDD.dll`, `mttvdd.cat`, signed by SignPath Foundation) | `e24210692b442b39af763536330ce78b423f19342b7a7792c26de3944e418b3a` | MIT, `LICENSE-VirtualDisplayDriver.txt` |
| `nefconc.exe` | `x64/nefconc.exe` from [nefarius/nefcon v1.14.0](https://github.com/nefarius/nefcon/releases/tag/v1.14.0) (`nefcon_v1.14.0.zip`, SHA-256 `a15557da…e669`), signed by Nefarius Software Solutions e.U. | `99ed0d588a1eb7c4306ac59aa5bc47f7458fb70d2870957829962203c7fb989d` | MIT, `LICENSE-nefcon.txt` |

To update: replace the file, and change its hash both here and in `virtual-display.ps1`.

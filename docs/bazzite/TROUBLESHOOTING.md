<!-- SPDX-License-Identifier: GPL-2.0-only -->

# Troubleshooting the Bazzite AKMOD installation

Keep the previous OSTree deployment available while testing. Do not unload a
working module while V4L2 or ALSA clients are using it, and do not use
`--force-vermagic` to load a module built for another kernel.

## No GC570D devices after reboot

Collect the deployment, package, module and PCI state:

```sh
uname -r
rpm-ostree status -v
rpm -q akmods akmod-gc570d gc570d
modinfo gc570d
lspci -nnk -d 1461:0054
journalctl -k -b --no-pager | grep -iE 'gc570d|module|lockdown'
```

Interpret the result in this order:

1. The booted deployment must list `akmods`, `akmod-gc570d` and `gc570d`.
2. `modinfo gc570d` must resolve a module beneath the running kernel release.
3. Its `vermagic` must match `uname -r`.
4. The PCI function must not be bound to `vfio-pci` or another driver.
5. Kernel logs must not report a signature, lockdown or module-format error.

If the booted deployment is not the newly staged one, reboot and select it from
the boot menu. If it is the new deployment but the module is absent, return to
the preceding deployment and inspect the failed `rpm-ostree`/AKMOD transaction.

## Missing matching kernel development files

Check the running image:

```sh
rpm -q kernel-devel kernel-devel-matched
ls -ld "/usr/lib/modules/$(uname -r)/build"
```

The development tree must correspond exactly to the target Bazzite kernel,
including the OGC release suffix. Do not substitute a generic Fedora tree for
an OGC kernel. Wait for a corrected image or boot the previous deployment when
the matching package is unavailable.

## Secure Boot rejects the module

```sh
mokutil --sb-state
modinfo gc570d | grep -E '^(signer|sig_key|sig_hashalgo):'
journalctl -k -b --no-pager | grep -iE 'verification|signature|lockdown'
```

The local workflow produces an unsigned module unless the owner adds a separate
signing process. Disable Secure Boot for this test path or sign with a key
trusted by the kernel. A personally enrolled key is not equivalent to a module
built and signed by Universal Blue, and does not imply compatibility with an
attestation or anti-cheat policy.

## Portable and AKMOD installations coexist

After the AKMOD deployment is proven to load and capture correctly, remove the
portable installation using the repository's supported uninstaller:

```sh
sudo ./scripts/uninstall-portable.sh
```

The uninstaller may ask you to close capture/audio clients and unload the
running module before completing. Until the AKMOD deployment has been tested,
leave the portable files intact so the preceding deployment remains usable.

## Bazzite update cannot compose a deployment

Local RPM layering participates in every future `rpm-ostree` composition. A
dependency or build failure can therefore prevent a new deployment from being
staged. Preserve the complete transaction output, keep using the current
working deployment and report the Bazzite image version, target kernel and
OpenGC570D package version.

As a recovery measure, remove the OpenGC570D layer, update Bazzite and reinstall
the AKMOD only after its compatibility with the new kernel is confirmed. This
restores updates but temporarily removes the locally managed driver from the
new deployment.

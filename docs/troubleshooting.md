# Troubleshooting log

Problems hit during the build, in order, with what caused them and what fixed them.

## 1. A hard reset damaged the new domain controller

**Symptom:** after promotion, the `lab.local` DNS zones did not exist and the AD Web Services service was disabled.

**Cause:** the script restarted `DC01` with `Restart-VM -Force`. That is a hard reset, like holding the power button. The server's event log confirmed it with event 6008, "The previous system shutdown was unexpected". It happened while Windows was still saving the new domain's settings.

**Fix:** the domain was empty, so it was removed and created again instead of being patched. The scripts now shut the VM down cleanly and then start it (`Restart-LabVM` in `LabCommon.ps1`).

**Lesson:** never hard reset a domain controller. After promoting one, check the DNS zones and services, not only that it starts.

## 2. DHCP rejected the DNS server

**Symptom:** `Set-DhcpServerv4OptionValue` failed with "192.168.10.10 is not a valid DNS server".

**Cause:** most likely problem 1. The command checks that the DNS server answers before saving it, and the zones were missing. The same script worked unchanged on the rebuilt domain.

**Fix:** `03-Install-DomainController.ps1` now waits for both DNS zones and stops with a clear error if they never appear.

## 3. No sign-in was possible between promotion and restart

**Symptom:** right after promotion, the script got "The credential is invalid" and could not restart the server.

**Cause:** once a server is promoted, Windows refuses new sign-ins until it restarts. The restart command needed a sign-in.

**Fix:** the restart now goes through Hyper-V's shutdown service, which needs no sign-in to the VM.

## 4. The administrator's name changed

**Symptom:** the script kept retrying for 27 minutes without connecting.

**Cause:** it was signing in as `Administrator`. After promotion, only `LAB\Administrator` worked.

**Fix:** `Wait-LabServerAdmin` tries both names and uses the one that works.

## 5. Windows Update restarted the host

**Symptom:** the build stopped overnight.

**Cause:** Windows Update restarted the laptop. Hyper-V saved `DC01` first, so it resumed from the same point with no damage.

**Lesson:** pause updates before a long unattended job.

## 6. Windows 10 stopped at the region question

**Symptom:** `PC01` had joined the domain but still showed first-run setup, signed in as the temporary account `defaultuser0`.

**Cause:** most likely the answer file. It set the region and keyboard for the installer but not for the first-run screens. The VM was also shut down soon after it first answered, which may have interrupted setup.

**Fix:** setup was completed by script and the temporary account was removed. The missing section was added to `client.xml`, but that change has not been tested with a new install.

## 7. The policy test looked like a failure

**Symptom:** the first screenshot showed a normal desktop with no block message, and the policy report was nearly empty.

**Cause:** `PC01` had about 130 MB of free memory and was slow. The report and the message both appeared about a minute later.

**Fix:** the results were collected again once the VM had caught up. The report shows the policy applied from `DC01`.

**Lesson:** check whether a machine is slow before deciding that a setting has failed.

## 8. Screenshots of the VM console crashed

**Symptom:** the capture helper ended with an access violation.

**Cause:** Hyper-V's image data starts with a 4-byte length header, so the copy ran past the end of the picture.

**Fix:** skip the first 4 bytes and copy exactly one frame.

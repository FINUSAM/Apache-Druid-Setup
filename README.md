# Apache Druid Setup

A single-machine **Apache Druid** install on Ubuntu, started with `bin/start-druid` and kept running by systemd under a dedicated `druid` user.

| Script | Runs on | What it does |
| --- | --- | --- |
| `01-install-druid.sh` | The Druid server | Installs Java 17, Python 3 and Perl, creates the `druid` user, downloads Druid and checks its SHA-512, extracts it to `/opt/druid` with a `current` symlink, and creates and starts the `druid` systemd service |

## Before you start

- Ubuntu 22.04 or 24.04 with internet access.
- Enough RAM and CPU. `start-druid` sizes itself from the machine's memory. Check the current minimum in the Druid quickstart.
- To change the version, edit `DRUID_VERSION` at the top of the script. See https://druid.apache.org/downloads/.

## Install

```bash
git clone <this-repo-url>
cd Apache-Druid-Setup
chmod +x *.sh
sudo ./01-install-druid.sh
```

Open the web console at `http://<your-server-ip>:8888`. Allow port 8888 only from networks you trust: the console has **no login** by default.

## Manage the service

```bash
sudo systemctl status druid
sudo journalctl -u druid -f
sudo systemctl restart druid
```

Druid's own logs are in `/opt/druid/current/log/`.

## Upgrade

1. Set the new `DRUID_VERSION` and run the script again. It extracts the new version next to the old one.
2. Copy any config changes you made in `conf/` to the new version.
3. The script switches the `current` symlink and restarts the service. Your data in `var/` stays inside the old version's folder, so move it across or point `druid.storage` and the metadata store to paths outside the install folder before you upgrade.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `verify-java` fails | Wrong Java version on `PATH` | `java -version` must show 17; `sudo update-alternatives --config java` |
| Service restarts in a loop, out-of-memory errors in logs | Machine too small | Use a bigger machine, or pass a memory limit: change `ExecStart` to `bin/start-druid -m 8g` |
| Console not reachable from your laptop | Firewall or security group | Open TCP 8888 to your IP only |
| Script 01: "Checksum mismatch" | Corrupted or partial download | Re-run the script |

## Notes

- This is the single-machine quickstart layout: every Druid service in one process tree. For production, run separate master, query and data servers.
- Upstream docs: https://druid.apache.org/docs/latest/tutorials/

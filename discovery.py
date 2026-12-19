"""Broadcast WinPad Remote on the local Wi-Fi network via mDNS (Zeroconf)."""

from __future__ import annotations

import socket

from zeroconf import IPVersion, ServiceInfo, Zeroconf

from config import PROTOCOL_VERSION, SERVICE_TYPE, UDP_PORT, WS_PORT


class LanBroadcaster:
    """Advertises _winpad._tcp.local. with WebSocket/UDP ports and PC hostname."""

    def __init__(self, host_ip: str) -> None:
        self.host_ip = host_ip
        self.hostname = socket.gethostname()
        self.zeroconf: Zeroconf | None = None
        self.info: ServiceInfo | None = None

    def start(self) -> None:
        try:
            service_name = f"{self.hostname}.{SERVICE_TYPE}"
            self.info = ServiceInfo(
                type_=SERVICE_TYPE,
                name=service_name,
                addresses=[socket.inet_aton(self.host_ip)],
                port=WS_PORT,
                properties={
                    "name": self.hostname,
                    "ws": str(WS_PORT),
                    "udp": str(UDP_PORT),
                    "v": str(PROTOCOL_VERSION),
                },
                server=f"{self.hostname.lower()}.local.",
            )
            self.zeroconf = Zeroconf(ip_version=IPVersion.V4Only)
            self.zeroconf.register_service(self.info)
        except Exception as exc:
            print(f"[discovery] mDNS broadcast disabled ({exc}). Manual IP still works.")

    def stop(self) -> None:
        if self.zeroconf and self.info:
            try:
                self.zeroconf.unregister_service(self.info)
            except Exception:
                pass
        if self.zeroconf:
            try:
                self.zeroconf.close()
            except Exception:
                pass
        self.zeroconf = None
        self.info = None

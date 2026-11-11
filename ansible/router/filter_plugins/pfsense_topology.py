"""Translate the homelab topology into pfsensible.core aggregate parameters."""

from ansible.errors import AnsibleFilterError


class _Topology:
    """Resolve the references used by `firewall.toml` against the topology."""

    def __init__(self, topology):
        self.topology = topology
        self.firewall = topology["firewall"]
        self.hosts = topology["hosts"]
        self.networks = topology["networks"]
        self.router_key = self.firewall["host"]
        self.groups = self.firewall.get("interface_groups", {})
        self.router_interfaces = self._router_interfaces()

    def _router_interfaces(self):
        """Map each network to the router interface attached to it."""
        router = self._host(self.router_key)
        interfaces = {}
        for key, iface in router["interfaces"].items():
            network = self._network(iface["network"])
            if "pfsense_descr" not in iface:
                raise AnsibleFilterError(f"hosts.{self.router_key}.interfaces.{key} has no pfsense_descr")
            port = key.replace("_", ".")
            vlan_id = network.get("vlan_id")
            if vlan_id is not None:
                parent, _, tag = port.partition(".")
                if tag != str(vlan_id):
                    raise AnsibleFilterError(
                        f"hosts.{self.router_key}.interfaces.{key} must be named <parent>_{vlan_id} "
                        f"to carry {iface['network']}"
                    )
            else:
                parent = None
            interfaces[iface["network"]] = dict(iface, port=port, parent=parent, vlan_id=vlan_id)
        return interfaces

    def _host(self, key):
        if key not in self.hosts:
            raise AnsibleFilterError(f"unknown host '{key}'")
        return self.hosts[key]

    def _network(self, key):
        if key not in self.networks:
            raise AnsibleFilterError(f"unknown network '{key}'")
        return self.networks[key]

    def host_address(self, key):
        host = self._host(key)
        if "primary_interface" not in host:
            raise AnsibleFilterError(f"host '{key}' has no primary interface")
        return host["interfaces"][host["primary_interface"]]["address"]

    def host_network(self, key):
        host = self._host(key)
        return host["interfaces"][host["primary_interface"]]["network"]

    def interface_descr(self, network):
        if network not in self.router_interfaces:
            raise AnsibleFilterError(f"the router has no interface on network '{network}'")
        return self.router_interfaces[network]["pfsense_descr"]

    def interface(self, ref):
        """A rule interface: a network, an interface group or a package-managed group."""
        if ref in self.networks:
            return self.interface_descr(ref)
        return ref

    def address(self, ref):
        """Translate an address reference into pfsensible's format."""
        negate = ref.startswith("!")
        ref = ref.lstrip("!")
        kind, _, value = ref.partition(":")
        if ref in ("any", "self"):
            result = "(self)" if ref == "self" else "any"
        elif kind == "host":
            alias = self._host(value).get("firewall_alias")
            result = alias["name"] if alias else self.host_address(value)
        elif kind == "alias":
            result = value
        elif kind == "net":
            result = "NET:" + self.interface_descr(value)
        elif kind == "ip":
            result = "IP:" + self.interface_descr(value)
        else:
            raise AnsibleFilterError(f"unknown address reference '{ref}'")
        return ("!" if negate else "") + result

    def port(self, ref):
        if isinstance(ref, int):
            return str(ref)
        kind, _, value = ref.partition(":")
        if kind == "service":
            return str(self.topology["services"][value]["port"])
        if kind == "monitoring":
            return str(self.topology["monitoring"]["targets"][value]["port"])
        raise AnsibleFilterError(f"unknown port reference '{ref}'")


def _vlans(topo):
    return [
        {"interface": iface["parent"], "vlan_id": iface["vlan_id"], "descr": iface.get("vlan_descr", "")}
        for iface in topo.router_interfaces.values()
        if iface["vlan_id"] is not None
    ]


def _interfaces(topo):
    # WAN and LAN carry gateways and IPv6 tracking: they stay managed by hand
    return [
        {
            "descr": iface["pfsense_descr"],
            "interface": iface["port"],
            "enable": True,
            "ipv4_type": "static",
            "ipv4_address": iface["address"],
            "ipv4_prefixlen": iface["prefix_length"],
        }
        for iface in topo.router_interfaces.values()
        if iface["vlan_id"] is not None
    ]


def _interface_groups(topo):
    return [
        {"name": name, "descr": group.get("descr", ""), "members": [topo.interface_descr(n) for n in group["networks"]]}
        for name, group in topo.groups.items()
    ]


def _aliases(topo):
    aliases = []
    host_aliases = [(key, host["firewall_alias"]) for key, host in topo.hosts.items() if "firewall_alias" in host]
    for key, alias in host_aliases:
        aliases.append(
            {"name": alias["name"], "type": "host", "address": topo.host_address(key), "descr": alias.get("descr", "")}
        )

    load_balancer = topo.topology.get("kubernetes", {}).get("load_balancer", {})
    if "firewall_alias" in load_balancer:
        alias = load_balancer["firewall_alias"]
        aliases.append(
            {"name": alias["name"], "type": "host", "address": load_balancer["address"], "descr": alias.get("descr", "")}
        )

    for name, alias in topo.firewall.get("aliases", {}).items():
        addresses = list(alias.get("addresses", [])) + [topo._network(n)["cidr"] for n in alias.get("networks", [])]
        aliases.append({"name": name, "type": alias["type"], "address": " ".join(addresses), "descr": alias.get("descr", "")})
    return aliases


def _rule(topo, rule):
    params = {
        "name": rule["name"],
        "interface": topo.interface(rule["interface"]),
        "action": rule.get("action", "pass"),
        "protocol": rule.get("protocol", "any"),
        "ipprotocol": rule.get("ipprotocol", "inet"),
        "source": topo.address(rule.get("source", "any")),
        "destination": topo.address(rule.get("destination", "any")),
        "log": rule.get("log", False),
    }
    if "port" in rule:
        params["destination_port"] = topo.port(rule["port"])
    return params


def _reverse_proxy_rules(topo):
    """Let the reverse proxy reach every upstream that sits behind another interface."""
    proxy = topo.firewall.get("reverse_proxy")
    if proxy is None:
        return []
    proxy_network = topo.host_network(proxy)

    upstreams = []
    for name, svc in sorted(topo.topology.get("services", {}).items()):
        proxied = svc.get("caddy_managed", True) and ("subdomain" in svc or "path_prefix" in svc)
        direct = svc.get("caddy_target", "direct") == "direct" and "vpn_ip" not in svc
        if proxied and direct and "host" in svc and "port" in svc:
            upstreams.append((name, svc["host"], svc["port"]))
    for name, route in sorted(topo.topology.get("stream_routes", {}).items()):
        upstreams.append((name, route["host"], route["port"]))

    rules = []
    for name, host, port in upstreams:
        # Traffic to the router itself or to the proxy's own network never crosses a filter
        if host == topo.router_key or topo.host_network(host) == proxy_network:
            continue
        rules.append(
            _rule(
                topo,
                {
                    "interface": proxy_network,
                    "name": f"Allow {proxy} to reach {name} on {host}",
                    "protocol": "tcp",
                    "source": f"host:{proxy}",
                    "destination": f"host:{host}",
                    "port": port,
                },
            )
        )
    return rules


def _port_forward(topo, forward):
    interface = topo.interface_descr(forward["interface"])
    params = {
        "descr": forward["name"],
        "interface": interface,
        "protocol": forward.get("protocol", "tcp"),
        "source": topo.address(forward.get("source", "any")),
        "destination": f"IP:{interface}:{forward['port']}",
        "target": f"{topo.address(forward['target'])}:{forward['target_port']}",
    }
    if "natreflection" in forward:
        params["natreflection"] = forward["natreflection"]
    return params


def pfsense_firewall(topology):
    """Return the pfsensible.core parameters describing the router's firewall."""
    topo = _Topology(topology)
    rules = [_rule(topo, rule) for rule in topo.firewall.get("rules", [])] + _reverse_proxy_rules(topo)

    seen = set()
    for rule in rules:
        key = (rule["interface"], rule["name"])
        if key in seen:
            raise AnsibleFilterError(f"duplicate rule '{rule['name']}' on {rule['interface']}")
        seen.add(key)

    return {
        "vlans": _vlans(topo),
        "interfaces": _interfaces(topo),
        "interface_groups": _interface_groups(topo),
        "aliases": _aliases(topo),
        "rules": rules,
        "nat_port_forwards": [_port_forward(topo, fwd) for fwd in topo.firewall.get("port_forwards", [])],
        # Filter rules associated to port forwards: pfsensible names them "NAT <forward>",
        # pfSense's web UI truncates the same name to 62 characters
        "nat_rule_names": sorted(
            {name for fwd in topo.firewall.get("port_forwards", []) for name in (f"NAT {fwd['name']}", f"NAT {fwd['name']}"[:62])}
        ),
    }


class FilterModule:
    def filters(self):
        return {"pfsense_firewall": pfsense_firewall}

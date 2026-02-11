#!/usr/bin/env python3
"""
Update node.yaml seeds (not seed_addrs!) with correct Aptos network address format
and Validator role. Using 'seeds' instead of 'seed_addrs' is critical because
seed_addrs always assigns PeerRole::ValidatorFullNode, but we need PeerRole::Validator
for validators to recognize each other and establish consensus connections.

Address format: /ip4/127.0.0.1/tcp/<port>/noise-ik/<pubkey_hex>/handshake/0

Usage: python3 update_seed_addrs.py <aptos_dir>
  aptos_dir: path to the aptos directory (containing configs/ and aptos.yml)
"""
import sys
from pathlib import Path
import yaml
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey

if len(sys.argv) < 2:
    print("Usage: python3 update_seed_addrs.py <aptos_dir>", file=sys.stderr)
    sys.exit(1)

ROOT = Path(sys.argv[1])
CONFIGS = ROOT / 'configs'
APTOPTS = ROOT / 'aptos.yml'

with open(str(APTOPTS), 'r') as f:
    doc = yaml.safe_load(f)
base_interceptor = doc.get('NetworkConfig', {}).get('BaseInterceptorPort', 10000)
num_replicas = doc.get('ProcessConfig', {}).get('NumReplicas', 3)

node_dirs = sorted([p for p in CONFIGS.iterdir() if p.name.startswith('node')])

def derive_public_key_hex(private_key_hex):
    if private_key_hex.startswith('0x') or private_key_hex.startswith('0X'):
        private_key_hex = private_key_hex[2:]
    private_bytes = bytes.fromhex(private_key_hex)
    private_key = X25519PrivateKey.from_private_bytes(private_bytes)
    public_key = private_key.public_key()
    return public_key.public_bytes_raw().hex()

node_info = {}
for idx, nd in enumerate(node_dirs):
    id_file = nd / 'validator-identity.yaml'
    if not id_file.exists():
        print(f'Warning: {nd} missing validator-identity.yaml')
        continue
    with open(id_file, 'r') as f:
        data = yaml.safe_load(f)
    account_address = data.get('account_address', '')
    network_private_key = data.get('network_private_key', '')
    if not account_address or not network_private_key:
        print(f'Error: missing fields in {id_file}')
        sys.exit(1)
    if account_address.startswith('0x'):
        account_address = account_address[2:]
    network_public_key = derive_public_key_hex(network_private_key)
    node_info[idx] = {'account_address': account_address, 'network_public_key': network_public_key}
    print(f'Node {idx}: account={account_address[:16]}..., pubkey={network_public_key[:16]}...')

def get_interceptor_port(sender, receiver):
    id = sender * num_replicas + receiver
    return base_interceptor + id

for idx, nd in enumerate(node_dirs):
    node_yaml = nd / 'node.yaml'
    if not node_yaml.exists():
        continue
    with open(node_yaml, 'r') as f:
        cfg = yaml.safe_load(f)

    # Build seeds with role: Validator (NOT seed_addrs which defaults to ValidatorFullNode)
    seeds = {}
    for j, info in node_info.items():
        if j == idx:
            continue
        port = get_interceptor_port(idx, j)
        pubkey = info['network_public_key']
        addr = f"/ip4/127.0.0.1/tcp/{port}/noise-ik/0x{pubkey}/handshake/0"
        peer_id = info['account_address']
        seeds[peer_id] = {
            'addresses': [addr],
            'keys': [f"0x{pubkey}"],
            'role': 'Validator',
        }

    # Remove old seed_addrs if present, set seeds instead
    vnet = cfg.setdefault('validator_network', {})
    vnet.pop('seed_addrs', None)
    vnet['seeds'] = seeds

    with open(node_yaml, 'w') as f:
        yaml.dump(cfg, f, default_flow_style=False, sort_keys=False)
    print(f'Updated {nd.name} with seeds (role=Validator): {list(seeds.keys())}')

print('Done!')

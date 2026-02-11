#!/usr/bin/env python3
"""Generate Aptos node configuration for DSTest."""

import os
import sys
import yaml
from pathlib import Path
import shutil


def create_node_config(node_id: int, num_nodes: int, node_dir: Path, waypoint_path: str) -> dict:
    """Create minimal Aptos validator configuration."""
    # Use replica ports (nodes listen on these, interceptors listen on 10000+)
    # BaseReplicaPort is 7000, so nodes listen on 7001, 7002, 7003
    base_listen_port = 7000
    listen_port = base_listen_port + node_id + 1
    
    # Use localhost for all nodes
    node_ip = "127.0.0.1"
    
    # Use absolute paths
    node_dir_abs = node_dir.absolute()
    waypoint_path_abs = Path(waypoint_path).absolute()
    
    # Different service ports for each node to avoid conflicts
    # Use a multiplier to ensure no overlap between services
    backup_service_port = 6180 + node_id
    inspection_service_port = 9100 + node_id
    admin_service_port = 9200 + node_id
    
    # Configuration
    config = {
        "base": {
            "role": "validator",
            "data_dir": str(node_dir_abs / "data"),
            "waypoint": {"from_file": str(waypoint_path_abs)}
        },
        "consensus": {
            "safety_rules": {
                "service": {"type": "local"},
                "backend": {
                    "type": "on_disk_storage",
                    "path": str(node_dir_abs / "secure_storage.json")
                },
                "initial_safety_rules_config": {
                    "from_file": {
                        "identity_blob_path": str(node_dir_abs / "validator-identity.yaml"),
                        "waypoint": {"from_file": str(waypoint_path_abs)}
                    }
                }
            }
        },
        "execution": {
            "genesis_file_location": str(node_dir_abs / "genesis.blob"),
            "concurrency_level": 1
        },
        "api": {
            "enabled": False
        },
        "admin_service": {
            "address": node_ip,
            "port": admin_service_port
        },
        "inspection_service": {
            "address": node_ip,
            "port": inspection_service_port
        },
        "storage": {
            "backup_service_address": f"{node_ip}:{backup_service_port}"
        },
        "validator_network": {
            "discovery_method": "none",
            "listen_address": f"/ip4/{node_ip}/tcp/{listen_port}",
            "identity": {
                "type": "from_file",
                "path": str(node_dir_abs / "validator-identity.yaml")
            },
            "seed_addrs": {},
            "seeds": {}
        }
    }
    
    return config


def generate_configs(num_nodes: int, output_dir: Path):
    """Generate multi-node Aptos configuration."""
    output_dir = output_dir.absolute()
    output_dir.mkdir(parents=True, exist_ok=True)
    print(f"[*] Generating {num_nodes}-node Aptos config for DSTest...")
    
    genesis_dir = Path("/home/luanli/dstest/aptos/genesis_files/0")
    if not genesis_dir.exists():
        print(f"[-] Genesis dir not found: {genesis_dir}")
        return False
    
    genesis_blob = genesis_dir / "genesis.blob"
    waypoint_file = Path("/home/luanli/dstest/aptos/genesis_files/waypoint.txt")
    
    if not genesis_blob.exists():
        print("[-] genesis.blob not found")
        return False
    
    if not waypoint_file.exists():
        print("[-] waypoint.txt not found")
        return False
    
    print(f"[*] Using genesis from: {genesis_dir}")
    print(f"[*] Copying genesis files to each node config...")
    
    # Generate config for each node
    for node_id in range(num_nodes):
        node_dir = output_dir / f"node{node_id}"
        node_dir.mkdir(exist_ok=True)
        
        # Copy genesis files
        shutil.copy(genesis_blob, node_dir / "genesis.blob")
        
        # Copy validator identity file (all nodes use the same for now)
        validator_identity = genesis_dir / "validator-identity.yaml"
        if validator_identity.exists():
            shutil.copy(validator_identity, node_dir / "validator-identity.yaml")
        else:
            print(f"[-] Identity file not found: {validator_identity}")
            return False
        
        # Copy VFN identity if it exists
        vfn_identity = genesis_dir / "vfn-identity.yaml"
        if vfn_identity.exists():
            shutil.copy(vfn_identity, node_dir / "vfn-identity.yaml")
        
        # Generate node config
        config = create_node_config(node_id, num_nodes, node_dir, str(waypoint_file))
        
        # Write config
        config_file = node_dir / "node.yaml"
        with open(config_file, 'w') as f:
            yaml.dump(config, f, default_flow_style=False, sort_keys=False)
        
        print(f"[+] Created config for node{node_id}: {config_file}")
        print(f"    - Admin service: 127.0.0.1:{9200 + node_id}")
        print(f"    - Inspection service: 127.0.0.1:{9100 + node_id}")
        print(f"    - Backup service: 127.0.0.1:{6180 + node_id}")
        print(f"    - Network listen: 127.0.0.1:{7001 + node_id}")
    
    return True


if __name__ == "__main__":
    # Default to 3 nodes
    num_nodes = 3
    output_dir = Path("/home/luanli/dstest/aptos/configs")
    
    if len(sys.argv) > 1:
        num_nodes = int(sys.argv[1])
    
    if len(sys.argv) > 2:
        output_dir = Path(sys.argv[2])
    
    success = generate_configs(num_nodes, output_dir)
    sys.exit(0 if success else 1)

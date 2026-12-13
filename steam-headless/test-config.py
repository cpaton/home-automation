#!/usr/bin/env python3
"""Check the real Compose model without starting containers or writing to Git."""
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

project = Path(__file__).resolve().parent
environment = {key: value for key, value in os.environ.items() if key != 'STEAM_HEADLESS_IP'}

with tempfile.TemporaryDirectory(prefix='steam-headless-check-') as directory:
    env = Path(directory) / '.env'
    env.write_text('STEAM_HEADLESS_IP=192.168.0.23\n')
    command = ['docker', 'compose', '--env-file', str(env), '-f', str(project / 'compose.yaml'), 'config', '--format', 'json']
    model = json.loads(subprocess.check_output(command, env=environment))
    assert model['name'] == 'steam-headless'
    assert set(model['services']) == {'desktop'}
    service = model['services']['desktop']
    assert re.fullmatch(r'josh5/steam-headless:2@sha256:[0-9a-f]{64}', service['image'])
    assert set(model['networks']) == {'trusted-lan'}
    network = model['networks']['trusted-lan']
    assert network['name'] == 'lan' and network['external'] is True
    assert not network.get('ipam') and not network.get('driver_opts')
    assert service['networks'] == {'trusted-lan': {'ipv4_address': '192.168.0.23'}}
    assert service['dns'] == ['192.168.0.1'] and service['dns_search'] == ['lan']
    assert not service.get('network_mode') and not service.get('ports')
    assert not service.get('privileged')
    assert service['cgroup'] == 'private'
    assert float(service['cpus']) == 8 and int(service['mem_limit']) == 12 * 1024**3
    assert service['pids_limit'] == 8192 and int(service['shm_size']) == 2 * 1024**3
    assert service['environment']['SHUI_ENCODER'] == 'amd-vaapi'
    assert service['environment']['INITIAL_DISPLAY_REFRESH'] == '60'
    mounts = {mount['target']: mount for mount in service['volumes']}
    for source, target in [('state', '/var/lib/steam-headless'), ('journal', '/var/log/journal'),
                           ('home', '/home/steamheadless'), ('games', '/mnt/games')]:
        assert mounts[target]['type'] == 'bind'
        assert mounts[target]['source'] == f'/opt/steam-headless/{source}'
    assert len(mounts) == 6
    assert mounts['/run/host-localtime']['read_only']
    assert mounts['/sys/devices/virtual/input']['read_only']
    assert {item['source'] for item in service['devices']} == {
        '/dev/dri/renderD128', '/dev/fuse', '/dev/uinput', '/dev/uhid'}
    assert service['stop_signal'] == 'SIGRTMIN+3'
    assert service['restart'] == 'unless-stopped'
    assert service['logging']['options'] == {'max-size': '10m', 'max-file': '3'}
    env.write_text('STEAM_HEADLESS_IP=\n')
    missing = subprocess.run(command, env=environment, capture_output=True, text=True)
    assert missing.returncode != 0 and 'STEAM_HEADLESS_IP' in missing.stderr

wrapper = ['bash', str(project / 'compose.sh'), 'config', '--format', 'json']
normal = json.loads(subprocess.check_output(wrapper, env=environment))
conflicting_environment = {**environment, 'STEAM_HEADLESS_IP': '192.168.0.22'}
conflicting = json.loads(subprocess.check_output(wrapper, env=conflicting_environment))
assert conflicting['services']['desktop']['networks'] == normal['services']['desktop']['networks'], \
    'An exported IP must not override the validated external .env'

print('PASS: isolated trusted network, external data, GPU/input devices, resource limits, missing-IP guard, and environment override protection')

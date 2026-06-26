# Docker network

```
docker network create -d macvlan -o parent=enp4s0 --subnet 192.168.10.0/24 --gateway 192.168.10.1 lt-lan
```
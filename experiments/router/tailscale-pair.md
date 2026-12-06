1. modify lan zone in /etc/config/firewall:
config zone
        option name             lan
        list   network          'lan'
        list device 'tailscale0' # add this
        option input            ACCEPT
        option output           ACCEPT
        option forward          ACCEPT
2. Modify iproute2 config in /etc/config/network
config route # unmodified
        option interface 'loopback'
        option type 'local'
        option target '0.0.0.0/0'
        option table '100'

config route # route for lan devices(tailscale enables backward route check, without it packets drop on output chain)
        option interface 'lan'
        option target '192.168.1.0'
        option netmask '255.255.255.0'
        option table 'vpn'

config rule # add mask 0xff to mark check as tailscale add own marks to 3rd byte usually
        option mark '0x1/0xff'
        option lookup 'vpn'
        option priority 101 # make sure it is not 0!

config rule # automatically redirect xray output packets(with mark 2) to main table. Without it them can accidently go to tailscale table and drops
        option mark '0x2/0xff'
        option lookup 'main'
        option priority 100 # make sure it is not 0!

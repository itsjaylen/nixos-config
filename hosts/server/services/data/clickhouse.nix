{ config, pkgs, ... }:

{
  sops.secrets."clickhouse_user_password_sha256" = {
    sopsFile = ../../../../secrets/server/apps.yaml;
  };

  services.clickhouse = {
    enable = true;
    serverConfig = {
      listen_host = "::";
    };
  };

  systemd.services.clickhouse.serviceConfig = {
    ExecStartPre = [
      "+${pkgs.writeShellScript "clickhouse-write-config" ''
        umask 077
        mkdir -p /etc/clickhouse-server/config.d /etc/clickhouse-server/users.d

        # Drop-in Prometheus endpoint config — overrides the commented-out
        # <prometheus> block in the main config.xml.
        cat > /etc/clickhouse-server/config.d/prometheus.xml <<EOF
        <clickhouse>
          <prometheus>
            <endpoint>/metrics</endpoint>
            <port>9363</port>
            <metrics>true</metrics>
            <events>true</events>
            <asynchronous_metrics>true</asynchronous_metrics>
            <status_info>true</status_info>
          </prometheus>
        </clickhouse>
        EOF

        # Restrict built-in passwordless default user to localhost only
        cat > /etc/clickhouse-server/users.d/default-restrict.xml <<EOF
        <clickhouse>
          <users>
            <default>
              <networks replace="replace">
                <ip>127.0.0.1</ip>
                <ip>::1</ip>
              </networks>
            </default>
          </users>
        </clickhouse>
        EOF

        # rustlog user fragment
        cat > /etc/clickhouse-server/users.d/rustlog.xml <<EOF
        <clickhouse>
          <users>
            <rustlog>
              <password_sha256_hex>$(cat ${
                config.sops.secrets."clickhouse_user_password_sha256".path
              })</password_sha256_hex>
              <networks>
                <ip>127.0.0.1</ip>
                <ip>::1</ip>
              </networks>
              <profile>default</profile>
              <quota>default</quota>
            </rustlog>
          </users>
        </clickhouse>
        EOF

        chown clickhouse:clickhouse \
          /etc/clickhouse-server/config.d/prometheus.xml \
          /etc/clickhouse-server/users.d/default-restrict.xml \
          /etc/clickhouse-server/users.d/rustlog.xml
        chmod 0400 \
          /etc/clickhouse-server/config.d/prometheus.xml \
          /etc/clickhouse-server/users.d/default-restrict.xml \
          /etc/clickhouse-server/users.d/rustlog.xml
      ''}"
    ];
  };

  # Only expose Prometheus metrics port (:9363) for K3s scraping; keep SQL ports (8123, 9000) local.
  networking.firewall.allowedTCPPorts = [ 9363 ];

  systemd.services.rustlog.after = [ "clickhouse.service" ];
  systemd.services.rustlog.requires = [ "clickhouse.service" ];
}

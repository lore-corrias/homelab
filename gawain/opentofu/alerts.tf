resource "grafana_message_template" "telegram" {
  name = "telegram"

  template = <<-EOT
    {{ define "telegram.node_down" -}}
    {{- range .Alerts -}}
    {{- if eq .Status "firing" }}
    <b> ⚠️ [{{ .Labels.severity | toUpper }}] {{ .Labels.alertname }} ⚠️ </b>
    <b>{{ .Labels.host }}</b> ({{ .Labels.site }}) is unreachable.

    Started: {{ .StartsAt | tz "Europe/Rome" | date "15:04 MST" }}
    Service: {{ .Labels.service }}
    Role: {{ .Labels.role }}

    <a href="{{ .DashboardURL }}">Dashboard</a> | <a href="{{ .SilenceURL }}">Silence</a>
    {{- else }}
    <b> ✅ [RESOLVED] {{ .Labels.alertname }} ✅ </b>
    <b>{{ .Labels.host }}</b> ({{ .Labels.site }}) is reachable again.

    Recovered: {{ .EndsAt | tz "Europe/Rome" | date "15:04 MST" }}
    <a href="{{ .DashboardURL }}">Dashboard</a>
    {{- end }}
    {{- end }}
    {{- end }}
  EOT
}

resource "grafana_contact_point" "telegram_contact" {
  name = "Telegram Bot Alerting"

  telegram {
    chat_id                  = data.sops_file.grafana_secrets.data["grafana.alerts.telegram.chat_id"]
    token                    = data.sops_file.grafana_secrets.data["grafana.alerts.telegram.token"]
    parse_mode               = "HTML"
    disable_web_page_preview = true
    message                  = "{{ template \"telegram.node_down\" . }}"
  }
}

# The existing root policy is empty. Route only NodeDown alerts to Telegram.
resource "grafana_notification_policy" "infrastructure" {
  contact_point = "empty"
  group_by      = ["grafana_folder", "alertname"]

  policy {
    contact_point   = grafana_contact_point.telegram_contact.name
    group_by        = ["alertname", "site", "host"]
    group_wait      = "30s"
    group_interval  = "5m"
    repeat_interval = "4h"

    matcher {
      label = "alertname"
      match = "="
      value = "NodeDown"
    }
  }
}

resource "grafana_rule_group" "rule_group_d92d99c581becc5f" {
  org_id           = 1
  name             = "infrastructure"
  folder_uid       = "efv3igavpjzlsc"
  interval_seconds = 60

  rule {
    name      = "NodeDown"
    condition = "C"

    data {
      ref_id = "A"

      relative_time_range {
        from = 600
        to   = 0
      }

      datasource_uid = "prometheus"
      model          = "{\"editorMode\":\"code\",\"expr\":\"up{job=\\\"node\\\"}\",\"instant\":true,\"intervalMs\":1000,\"maxDataPoints\":43200,\"range\":false,\"refId\":\"A\"}"
    }
    data {
      ref_id = "B"

      relative_time_range {
        from = 0
        to   = 0
      }

      datasource_uid = "-100"
      model          = "{\"datasource\":{\"type\":\"__expr__\",\"uid\":\"-100\"},\"expression\":\"A\",\"intervalMs\":1000,\"maxDataPoints\":43200,\"reducer\":\"last\",\"refId\":\"B\",\"settings\":{\"mode\":\"dropNN\"},\"type\":\"reduce\"}"
    }
    data {
      ref_id = "C"

      relative_time_range {
        from = 0
        to   = 0
      }

      datasource_uid = "-100"
      model          = "{\"conditions\":[{\"evaluator\":{\"params\":[1],\"type\":\"lt\"},\"operator\":{\"type\":\"and\"},\"query\":{\"params\":[\"C\"]},\"reducer\":{\"params\":[],\"type\":\"last\"},\"type\":\"query\"}],\"datasource\":{\"type\":\"__expr__\",\"uid\":\"-100\"},\"expression\":\"B\",\"intervalMs\":1000,\"maxDataPoints\":43200,\"refId\":\"C\",\"type\":\"threshold\"}"
    }

    no_data_state  = "NoData"
    exec_err_state = "Error"
    for            = "5m"
    annotations = {
      __dashboardUid__ = "fe4d42ac-aa52-4499-b86b-4fe5e711d1a5"
      __panelId__      = "1"
      description      = "{{ $labels.host }} at {{ $labels.site }} has been unreachable for 5 minutes."
      summary          = "Node exporter is unreachable"
    }
    labels = {
      service  = "node-exporter"
      severity = "critical"
    }
    is_paused = false
  }
  rule {
    name      = "NodeRootFilesystemLowSpace"
    condition = "C"

    data {
      ref_id = "A"

      relative_time_range {
        from = 600
        to   = 0
      }

      datasource_uid = "prometheus"
      model          = "{\"editorMode\":\"code\",\"expr\":\"min by (host, site) (\\n       (\\n         node_filesystem_avail_bytes{\\n           job=\\\"node\\\",\\n           mountpoint=\\\"/\\\",\\n           fstype!~\\\"tmpfs|overlay\\\"\\n         }\\n         /\\n         node_filesystem_size_bytes{\\n           job=\\\"node\\\",\\n           mountpoint=\\\"/\\\",\\n           fstype!~\\\"tmpfs|overlay\\\"\\n         }\\n       ) * 100\\n       and\\n       node_filesystem_readonly{\\n         job=\\\"node\\\",\\n         mountpoint=\\\"/\\\",\\n         fstype!~\\\"tmpfs|overlay\\\"\\n       } == 0\\n     )\",\"instant\":true,\"intervalMs\":1000,\"legendFormat\":\"__auto\",\"maxDataPoints\":43200,\"range\":false,\"refId\":\"A\"}"
    }
    data {
      ref_id     = "C"
      query_type = "expression"

      relative_time_range {
        from = 0
        to   = 0
      }

      datasource_uid = "__expr__"
      model          = "{\"conditions\":[{\"evaluator\":{\"params\":[10],\"type\":\"lt\"},\"operator\":{\"type\":\"and\"},\"query\":{\"params\":[\"C\"]},\"reducer\":{\"params\":[],\"type\":\"last\"},\"type\":\"query\"}],\"datasource\":{\"type\":\"__expr__\",\"uid\":\"__expr__\"},\"expression\":\"A\",\"intervalMs\":1000,\"maxDataPoints\":43200,\"refId\":\"C\",\"type\":\"threshold\"}"
    }

    no_data_state  = "NoData"
    exec_err_state = "Error"
    for            = "30m"
    annotations = {
      __dashboardUid__ = "fe4d42ac-aa52-4499-b86b-4fe5e711d1a5"
      __panelId__      = "156"
      description      = "{{ $labels.host }} at {{ $labels.site }} has its disk filled for >90%."
      summary          = "Node exporter has FS almost filled."
    }
    labels = {
      service  = "node-exporter"
      severity = "warning"
    }
    is_paused = false

    notification_settings {
      contact_point = "Telegram Bot Alerting"
    }
  }
  rule {
    name      = "NodeFilesystemSpaceFillingUp"
    condition = "C"

    data {
      ref_id = "A"

      relative_time_range {
        from = 600
        to   = 0
      }

      datasource_uid = "prometheus"
      model          = "{\"editorMode\":\"code\",\"expr\":\"min by (host, site) (\\n    predict_linear(node_filesystem_avail_bytes{job=\\\"node\\\", mountpoint=\\\"/\\\", fstype!~\\\"tmpfs|overlay\\\"}[6h], 6*60*60)\\n    and\\n    node_filesystem_readonly{job=\\\"node\\\", mountpoint=\\\"/\\\", fstype!~\\\"tmpfs|overlay\\\"} == 0\\n)\",\"instant\":true,\"legendFormat\":\"__auto\",\"range\":false,\"refId\":\"A\"}"
    }
    data {
      ref_id     = "C"
      query_type = "expression"

      relative_time_range {
        from = 0
        to   = 0
      }

      datasource_uid = "__expr__"
      model          = "{\"conditions\":[{\"evaluator\":{\"params\":[0],\"type\":\"lt\"},\"operator\":{\"type\":\"and\"},\"query\":{\"params\":[\"C\"]},\"reducer\":{\"params\":[],\"type\":\"last\"},\"type\":\"query\"}],\"datasource\":{\"type\":\"__expr__\",\"uid\":\"__expr__\"},\"expression\":\"A\",\"refId\":\"C\",\"type\":\"threshold\"}"
    }

    no_data_state  = "NoData"
    exec_err_state = "Error"
    for            = "1h"
    annotations = {
      __dashboardUid__ = "fe4d42ac-aa52-4499-b86b-4fe5e711d1a5"
      __panelId__      = "156"
      description      = "{{ $labels.host }} at {{ $labels.site }} will fill its disk in 6h."
      summary          = "Node exporter is filling its disk."
    }
    labels = {
      service  = "node-exporter"
      severity = "critical"
    }
    is_paused = false

    notification_settings {
      contact_point = "Telegram Bot Alerting"
    }
  }
}

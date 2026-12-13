resource "yandex_alb_target_group" "web" {
  name = "${var.prefix}-targets"
  dynamic "target" {
    for_each = yandex_compute_instance.web
    content {
      subnet_id  = yandex_vpc_subnet.private.id
      ip_address = target.value.network_interface[0].ip_address
    }
  }
}

resource "yandex_alb_backend_group" "web" {
  name = "${var.prefix}-backends"
  http_backend {
    name             = "web"
    port             = 8080
    weight           = 1
    target_group_ids = [yandex_alb_target_group.web.id]
    load_balancing_config {
      mode            = "ROUND_ROBIN"
      panic_threshold = 0
    }
    healthcheck {
      timeout             = "1s"
      interval            = "2s"
      healthy_threshold   = 2
      unhealthy_threshold = 2
      http_healthcheck {
        path = "/health"
      }
    }
  }
}

resource "yandex_alb_http_router" "main" {
  name = "${var.prefix}-router"
}

resource "yandex_alb_virtual_host" "main" {
  name           = "${var.prefix}-host"
  http_router_id = yandex_alb_http_router.main.id
  route {
    name = "all"
    http_route {
      http_route_action {
        backend_group_id = yandex_alb_backend_group.web.id
        timeout          = "30s"
      }
    }
  }
}

resource "yandex_alb_load_balancer" "main" {
  name               = "${var.prefix}-alb"
  network_id         = yandex_vpc_network.main.id
  security_group_ids = [yandex_vpc_security_group.alb.id]
  allocation_policy {
    location {
      zone_id   = var.zone
      subnet_id = yandex_vpc_subnet.public.id
    }
  }
  auto_scale_policy {
    min_zone_size = 2
    max_size      = 2
  }
  listener {
    name = "http"
    endpoint {
      ports = [80]
      address {
        external_ipv4_address {}
      }
    }
    http {
      handler {
        http_router_id = yandex_alb_http_router.main.id
      }
    }
  }
}

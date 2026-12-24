terraform {
  required_version = ">= 1.11"
  required_providers {
    aws    = { source = "hashicorp/aws", version = "~> 6.0" }
    random = { source = "hashicorp/random", version = "~> 3.7" }
  }
}

variable "vpc_id" { type = string }
variable "public_subnet_ids" { type = list(string) }
variable "private_subnet_ids" { type = list(string) }
variable "certificate_arn" { type = string }   # vault と sso の両方を含む ACM の証明書
variable "admin_cidrs" { type = list(string) } # Keycloak の管理画面を開ける接続元

locals {
  vault_host = "vault.example.com"
  sso_host   = "sso.example.com"
  realm      = "example"
}

ephemeral "random_password" "this" {
  for_each = toset(["vaultwarden", "keycloak", "client", "bootstrap"])
  length   = 40
  special  = false
}

resource "aws_secretsmanager_secret" "app" {
  name = "vaultwarden-sso"
}

resource "aws_secretsmanager_secret_version" "app" {
  secret_id = aws_secretsmanager_secret.app.id
  secret_string_wo = jsonencode({
    vaultwarden_db_password = ephemeral.random_password.this["vaultwarden"].result
    vaultwarden_db_url      = "postgresql://vaultwarden:${ephemeral.random_password.this["vaultwarden"].result}@${aws_db_instance.this.address}:5432/vaultwarden?sslmode=require"
    keycloak_db_password    = ephemeral.random_password.this["keycloak"].result
    sso_client_secret       = ephemeral.random_password.this["client"].result
    bootstrap_password      = ephemeral.random_password.this["bootstrap"].result
  })
  secret_string_wo_version = 1 # 値を作り直すときだけ増やす
}

resource "aws_security_group" "alb" {
  name   = "vaultwarden-sso-alb"
  vpc_id = var.vpc_id
  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "app" {
  name   = "vaultwarden-sso-app"
  vpc_id = var.vpc_id
  dynamic "ingress" {
    for_each = [80, 8080, 9000] # Vaultwarden、Keycloak、Keycloak のヘルスチェック
    content {
      from_port       = ingress.value
      to_port         = ingress.value
      protocol        = "tcp"
      security_groups = [aws_security_group.alb.id]
    }
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "data" {
  name   = "vaultwarden-sso-data"
  vpc_id = var.vpc_id
  dynamic "ingress" {
    for_each = [5432, 2049] # RDS と EFS
    content {
      from_port       = ingress.value
      to_port         = ingress.value
      protocol        = "tcp"
      security_groups = [aws_security_group.app.id]
    }
  }
}

resource "aws_db_subnet_group" "this" {
  name       = "vaultwarden-sso"
  subnet_ids = var.private_subnet_ids
}

resource "aws_db_instance" "this" {
  identifier                  = "vaultwarden-sso"
  engine                      = "postgres"
  engine_version              = "17"
  instance_class              = "db.t4g.micro"
  allocated_storage           = 20
  storage_type                = "gp3"
  storage_encrypted           = true
  username                    = "postgres"
  manage_master_user_password = true
  db_subnet_group_name        = aws_db_subnet_group.this.name
  vpc_security_group_ids      = [aws_security_group.data.id]
  backup_retention_period     = 14
  deletion_protection         = true
  final_snapshot_identifier   = "vaultwarden-sso-final"
}

resource "aws_efs_file_system" "data" {
  encrypted = true
}

resource "aws_efs_backup_policy" "data" {
  file_system_id = aws_efs_file_system.data.id
  backup_policy { status = "ENABLED" }
}

resource "aws_efs_mount_target" "data" {
  count           = length(var.public_subnet_ids)
  file_system_id  = aws_efs_file_system.data.id
  subnet_id       = var.public_subnet_ids[count.index]
  security_groups = [aws_security_group.data.id]
}

resource "aws_lb" "this" {
  name                       = "vaultwarden-sso"
  load_balancer_type         = "application"
  subnets                    = var.public_subnet_ids
  security_groups            = [aws_security_group.alb.id]
  drop_invalid_header_fields = true
  enable_deletion_protection = true
}

resource "aws_lb_target_group" "vaultwarden" {
  name        = "vaultwarden"
  target_type = "ip"
  port        = 80
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  health_check { path = "/alive" }
}

resource "aws_lb_target_group" "keycloak" {
  name        = "keycloak"
  target_type = "ip"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  health_check {
    path = "/health/ready"
    port = "9000"
  }
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn
  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      status_code  = "404"
    }
  }
}

resource "aws_lb_listener_rule" "vaultwarden" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10
  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.vaultwarden.arn
  }
  condition {
    host_header { values = [local.vault_host] }
  }
}

# 誰でも使えるのは、ログインに必要なパスだけ
resource "aws_lb_listener_rule" "keycloak_public" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 20
  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.keycloak.arn
  }
  condition {
    host_header { values = [local.sso_host] }
  }
  condition {
    path_pattern { values = ["/realms/${local.realm}/*", "/resources/*"] }
  }
}

# 管理画面を含むすべてのパスは、管理者の接続元からだけ
resource "aws_lb_listener_rule" "keycloak_admin" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 30
  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.keycloak.arn
  }
  condition {
    host_header { values = [local.sso_host] }
  }
  condition {
    source_ip { values = var.admin_cidrs }
  }
}

data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "execution" {
  name               = "vaultwarden-sso-execution"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "read_secrets" {
  name = "read-secrets"
  role = aws_iam_role.execution.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "secretsmanager:GetSecretValue"
      Resource = [aws_secretsmanager_secret.app.arn, aws_db_instance.this.master_user_secret[0].secret_arn]
    }]
  })
}

# Keycloak のコンテナに ECS Exec で入るための権限
resource "aws_iam_role" "keycloak" {
  name               = "vaultwarden-sso-keycloak"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_role_policy" "ecs_exec" {
  name = "ecs-exec"
  role = aws_iam_role.keycloak.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssmmessages:CreateControlChannel", "ssmmessages:CreateDataChannel", "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel"]
      Resource = "*"
    }]
  })
}

locals {
  images = {
    vaultwarden = "ghcr.io/dani-garcia/vaultwarden:1.38.0"
    keycloak    = "docker.io/keycloak/keycloak:26.8.4"
    postgres    = "public.ecr.aws/docker/library/postgres:17"
  }
  secret = { for k in ["vaultwarden_db_password", "vaultwarden_db_url", "keycloak_db_password", "sso_client_secret", "bootstrap_password"] :
    k => "${aws_secretsmanager_secret.app.arn}:${k}::"
  }
  log = { for k in ["vaultwarden", "keycloak", "db-init"] : k => {
    logDriver = "awslogs"
    options = {
      awslogs-group         = aws_cloudwatch_log_group.this.name
      awslogs-region        = data.aws_region.current.region
      awslogs-stream-prefix = k
    }
  } }
}

data "aws_region" "current" {}

resource "aws_cloudwatch_log_group" "this" {
  name              = "/ecs/vaultwarden-sso"
  retention_in_days = 90
}

resource "aws_ecs_cluster" "this" {
  name = "vaultwarden-sso"
}

resource "aws_ecs_task_definition" "vaultwarden" {
  family                   = "vaultwarden"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn
  runtime_platform {
    cpu_architecture        = "ARM64"
    operating_system_family = "LINUX"
  }
  volume {
    name = "data"
    efs_volume_configuration {
      file_system_id     = aws_efs_file_system.data.id
      transit_encryption = "ENABLED"
    }
  }
  container_definitions = jsonencode([{
    name             = "vaultwarden"
    image            = local.images.vaultwarden
    essential        = true
    portMappings     = [{ containerPort = 80 }]
    mountPoints      = [{ sourceVolume = "data", containerPath = "/data" }]
    logConfiguration = local.log["vaultwarden"]
    environment = [for k, v in {
      DOMAIN                  = "https://${local.vault_host}"
      IP_HEADER               = "X-Forwarded-For"
      SIGNUPS_ALLOWED         = "false"
      PASSWORD_HINTS_ALLOWED  = "false"
      ORG_CREATION_USERS      = "admin@example.com"
      ORG_EVENTS_ENABLED      = "true"
      SSO_ENABLED             = "true"
      SSO_ONLY                = "true"
      SSO_SIGNUPS_MATCH_EMAIL = "false"
      SSO_AUTHORITY           = "https://${local.sso_host}/realms/${local.realm}"
      SSO_SCOPES              = "profile email offline_access"
      SSO_CLIENT_ID           = "vaultwarden"
    } : { name = k, value = v }]
    secrets = [
      { name = "DATABASE_URL", valueFrom = local.secret.vaultwarden_db_url },
      { name = "SSO_CLIENT_SECRET", valueFrom = local.secret.sso_client_secret },
    ]
  }])
}

resource "aws_ecs_task_definition" "keycloak" {
  family                   = "keycloak"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 512
  memory                   = 2048
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.keycloak.arn
  runtime_platform {
    cpu_architecture        = "ARM64"
    operating_system_family = "LINUX"
  }
  container_definitions = jsonencode([{
    name             = "keycloak"
    image            = local.images.keycloak
    command          = ["start"]
    essential        = true
    portMappings     = [{ containerPort = 8080 }, { containerPort = 9000 }]
    logConfiguration = local.log["keycloak"]
    environment = [for k, v in {
      KC_DB                       = "postgres"
      KC_DB_URL                   = "jdbc:postgresql://${aws_db_instance.this.address}:5432/keycloak?sslmode=require"
      KC_DB_USERNAME              = "keycloak"
      KC_HOSTNAME                 = "https://${local.sso_host}"
      KC_HTTP_ENABLED             = "true"
      KC_PROXY_HEADERS            = "xforwarded"
      KC_HEALTH_ENABLED           = "true"
      KC_BOOTSTRAP_ADMIN_USERNAME = "tmpadmin"
    } : { name = k, value = v }]
    secrets = [
      { name = "KC_DB_PASSWORD", valueFrom = local.secret.keycloak_db_password },
      { name = "KC_BOOTSTRAP_ADMIN_PASSWORD", valueFrom = local.secret.bootstrap_password },
      { name = "VAULTWARDEN_CLIENT_SECRET", valueFrom = local.secret.sso_client_secret },
    ]
  }])
}

resource "aws_ecs_service" "vaultwarden" {
  name                               = "vaultwarden"
  cluster                            = aws_ecs_cluster.this.id
  task_definition                    = aws_ecs_task_definition.vaultwarden.arn
  launch_type                        = "FARGATE"
  desired_count                      = 1
  deployment_minimum_healthy_percent = 0 # 古いタスクを止めてから新しいタスクを起動する
  deployment_maximum_percent         = 100
  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = true
  }
  load_balancer {
    target_group_arn = aws_lb_target_group.vaultwarden.arn
    container_name   = "vaultwarden"
    container_port   = 80
  }
  depends_on = [aws_lb_listener.https, aws_efs_mount_target.data]
}

resource "aws_ecs_service" "keycloak" {
  name                               = "keycloak"
  cluster                            = aws_ecs_cluster.this.id
  task_definition                    = aws_ecs_task_definition.keycloak.arn
  launch_type                        = "FARGATE"
  desired_count                      = 1
  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100
  health_check_grace_period_seconds  = 300
  enable_execute_command             = true
  network_configuration {
    subnets          = var.public_subnet_ids
    security_groups  = [aws_security_group.app.id]
    assign_public_ip = true
  }
  load_balancer {
    target_group_arn = aws_lb_target_group.keycloak.arn
    container_name   = "keycloak"
    container_port   = 8080
  }
  depends_on = [aws_lb_listener.https]
}

resource "aws_ecs_task_definition" "db_init" {
  family                   = "vaultwarden-sso-db-init"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.execution.arn
  runtime_platform {
    cpu_architecture        = "ARM64"
    operating_system_family = "LINUX"
  }
  container_definitions = jsonencode([{
    name             = "db-init"
    image            = local.images.postgres
    logConfiguration = local.log["db-init"]
    command = ["bash", "-ec", <<-EOT
      for u in vaultwarden keycloak; do
        v="$${u^^}_PASSWORD"
        psql -v ON_ERROR_STOP=1 -v u="$u" -v p="$${!v}" <<'SQL'
      CREATE ROLE :"u" LOGIN PASSWORD :'p';
      GRANT :"u" TO CURRENT_USER;
      CREATE DATABASE :"u" OWNER :"u";
      REVOKE ALL ON DATABASE :"u" FROM PUBLIC;
      SQL
      done
    EOT
    ]
    environment = [
      { name = "PGHOST", value = aws_db_instance.this.address },
      { name = "PGUSER", value = "postgres" },
      { name = "PGDATABASE", value = "postgres" },
      { name = "PGSSLMODE", value = "require" },
    ]
    secrets = [
      { name = "PGPASSWORD", valueFrom = "${aws_db_instance.this.master_user_secret[0].secret_arn}:password::" },
      { name = "VAULTWARDEN_PASSWORD", valueFrom = local.secret.vaultwarden_db_password },
      { name = "KEYCLOAK_PASSWORD", valueFrom = local.secret.keycloak_db_password },
    ]
  }])
}

-- SmartCermat admin database. Safe to run more than once.
-- All times are stored in UTC.

SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS admins (
  id            INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  username      VARCHAR(50)  NOT NULL,
  display_name  VARCHAR(100) NOT NULL DEFAULT '',
  password_hash VARCHAR(255) NOT NULL,
  active        TINYINT(1)   NOT NULL DEFAULT 1,
  created_at    DATETIME     NOT NULL,
  last_login    DATETIME     NULL,
  UNIQUE KEY uq_admins_username (username)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS login_attempts (
  id         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  username   VARCHAR(50)  NOT NULL,
  ip         VARCHAR(45)  NOT NULL,
  success    TINYINT(1)   NOT NULL,
  created_at DATETIME     NOT NULL,
  KEY idx_login_ip (ip, created_at),
  KEY idx_login_user (username, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Financial education shown in the app's Learn section.
CREATE TABLE IF NOT EXISTS articles (
  id         INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  title      VARCHAR(160) NOT NULL,
  summary    VARCHAR(300) NOT NULL DEFAULT '',
  body       MEDIUMTEXT   NOT NULL,
  category   VARCHAR(40)  NOT NULL DEFAULT 'Money Basics',
  language   CHAR(2)      NOT NULL DEFAULT 'en',
  status     ENUM('draft','published') NOT NULL DEFAULT 'draft',
  sort_order INT          NOT NULL DEFAULT 0,
  created_by INT UNSIGNED NULL,
  created_at DATETIME     NOT NULL,
  updated_at DATETIME     NOT NULL,
  KEY idx_articles_list (status, language, sort_order)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- A banner shown at the top of the app's Home screen.
CREATE TABLE IF NOT EXISTS announcements (
  id         INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  title      VARCHAR(120) NOT NULL,
  message    VARCHAR(500) NOT NULL,
  level      ENUM('info','warning','success') NOT NULL DEFAULT 'info',
  starts_at  DATETIME NULL,
  ends_at    DATETIME NULL,
  active     TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME NOT NULL,
  updated_at DATETIME NOT NULL,
  KEY idx_announcements_active (active, starts_at, ends_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Name/value settings (see inc/defaults.php for the names and defaults).
CREATE TABLE IF NOT EXISTS settings (
  name       VARCHAR(60) NOT NULL PRIMARY KEY,
  value      TEXT        NOT NULL,
  updated_at DATETIME    NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Messages sent from the app. install_hash is a salted hash of a random
-- per-install id: it is not tied to an account or a person.
CREATE TABLE IF NOT EXISTS feedback (
  id           INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  install_hash CHAR(64)     NOT NULL,
  category     ENUM('bug','idea','other') NOT NULL DEFAULT 'other',
  message      TEXT         NOT NULL,
  rating       TINYINT      NULL,
  app_version  VARCHAR(20)  NOT NULL DEFAULT '',
  status       ENUM('new','read','resolved') NOT NULL DEFAULT 'new',
  admin_note   VARCHAR(500) NOT NULL DEFAULT '',
  created_at   DATETIME     NOT NULL,
  KEY idx_feedback_status (status, created_at),
  KEY idx_feedback_install (install_hash, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- One row per AI request that went through the proxy. Only numbers are
-- stored. What users typed, and what the AI answered, is never saved.
CREATE TABLE IF NOT EXISTS ai_usage (
  id            BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  created_at    DATETIME     NOT NULL,
  install_hash  CHAR(64)     NOT NULL,
  task          VARCHAR(20)  NOT NULL DEFAULT '',
  model         VARCHAR(60)  NOT NULL DEFAULT '',
  status        SMALLINT     NOT NULL,
  latency_ms    INT          NOT NULL DEFAULT 0,
  prompt_tokens INT          NULL,
  output_tokens INT          NULL,
  KEY idx_ai_created (created_at),
  KEY idx_ai_install (install_hash, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS audit_log (
  id         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
  admin_id   INT UNSIGNED NULL,
  admin_name VARCHAR(50)  NOT NULL DEFAULT '',
  action     VARCHAR(60)  NOT NULL,
  detail     VARCHAR(255) NOT NULL DEFAULT '',
  ip         VARCHAR(45)  NOT NULL DEFAULT '',
  created_at DATETIME     NOT NULL,
  KEY idx_audit_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

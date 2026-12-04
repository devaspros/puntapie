require "fileutils"
require "shellwords"

# Copied from: https://github.com/mattbrictson/rails-template
#
# Add this template directory to source_paths so that Thor actions like
# copy_file and template resolve against our source files. If this file was
# invoked remotely via HTTP, that means the files are not present locally.
#
# In that case, use `git clone` to download them to a local temporary dir.
def add_template_repository_to_source_path
  if __FILE__ =~ %r{\Ahttps?://}
    require "tmpdir"
    source_paths.unshift(tempdir = Dir.mktmpdir("puntapie-"))
    at_exit { FileUtils.remove_entry(tempdir) }
    git clone: [
      "--quiet",
      "https://github.com/devaspros/puntapie.git",
      tempdir
    ].map(&:shellescape).join(" ")

    if (branch = __FILE__[%r{puntapie/(.+)/template.rb}, 1])
      Dir.chdir(tempdir) { git checkout: branch }
    end
  else
    source_paths.unshift(File.dirname(__FILE__))
  end
end

# Inserta la línea al final de la clase Application, después de load_defaults.
# `environment` la pondría justo después de `class Application`, antes de load_defaults.
def add_app_config(line)
  inject_into_file "config/application.rb", "    #{line}\n", before: "  end\nend"
end

def set_application_name
  add_app_config "config.application_name = Rails.application.class.module_parent_name"
end

def silence_dart_sass_warnings
  # Dart Sass: no mostrar los avisos que genera Bootstrap 5.3 (@import y funciones globales)
  add_app_config "config.sass.quiet_deps = true"
  add_app_config 'config.sass.silence_deprecations = ["import"]'
end

# Rails 8 genera la app para Propshaft. La plantilla usa Sprockets (por dartsass-sprockets):
# aquí se recupera la configuración de 7.2. app/assets/config/manifest.js se copia antes del bundle.
def configure_sprockets
  environment "config.assets.compile = false", env: "production"
  environment "config.assets.quiet = true", env: "development"
end

def disable_default_generators
  file 'config/initializers/generators.rb', <<~CODE
    Rails.application.config.generators do |g|
      g.javascripts false
      g.jbuilder false
      g.stylesheets false
      g.assets false
      g.helper false
      g.view_specs false
      g.helper_specs false
    end
  CODE
end

def stop_spring
  run "spring stop"
end

def add_users
  generate "devise:install"

  gsub_file "config/initializers/devise.rb",
            "# config.confirm_within = 3.days",
            "config.confirm_within = 24.hours"

  gsub_file "config/initializers/devise.rb",
            "config.password_length = 6..128",
            "config.password_length = 10..128"

  gsub_file "config/initializers/devise.rb",
            "config.mailer_sender = 'please-change-me-at-config-initializers-devise@example.com'",
            'config.mailer_sender = "CHANGE-ME"'

  gsub_file "config/initializers/devise.rb",
            "# config.mailer = 'Devise::Mailer'",
            'config.mailer = "AppMailer"'

  generate :devise, "User", "first_name:string", "last_name:string", "admin:boolean"

  in_root do
    migration = Dir.glob("db/migrate/*").max_by{ |f| File.mtime(f) }
    gsub_file migration, /:admin/, ":admin, default: false"
  end
end

def add_authorization
  generate "pundit:install"
end

def add_solid_trifecta
  # rails new 8.0 ya corrió solid_cache:install, solid_queue:install y solid_cable:install antes de
  # after_bundle: crean queue.yml, recurring.yml, bin/jobs y los *_schema.rb, y production.rb ya trae
  # queue_adapter, connects_to y cache_store.
  copy_file "config/cache.yml", force: true
  copy_file "config/cable.yml", force: true

  development_solid_queue = <<~CONFIG
    config.active_job.queue_adapter = :solid_queue
    config.solid_queue.connects_to = { database: { writing: :queue } }
    config.solid_queue.logger = ActiveSupport::Logger.new(STDOUT)
  CONFIG

  environment(development_solid_queue, env: "development")

  # Mission Control usa la autenticación de Devise definida en routes.rb.
  add_app_config "config.mission_control.jobs.http_basic_auth_enabled = false"
end

def set_locales
  add_app_config "config.i18n.default_locale = :es"

  copy_file "config/locales/devise.es.yml", force: true
  copy_file "config/locales/es-CO.yml", force: true
  copy_file "config/locales/models.es.yml", force: true
  copy_file "config/locales/views.es.yml", force: true
end

def copy_templates
  remove_file "config/credentials.yml.enc"
  remove_file "config/master.key"
  remove_file "app/assets/stylesheets/application.css"

  copy_file "Procfile.dev"
  copy_file ".foreman"
  copy_file ".env.example"
  copy_file ".env"
  copy_file ".env.test"
  copy_file ".editorconfig"
  copy_file "lib/tasks/annotate_rb.rake"
  copy_file ".annotaterb.yml"

  copy_file "gitignore", ".gitignore", force: true

  copy_file "config/routes.rb", force: true
  copy_file "config/database.yml", force: true
  copy_file "config/nginx.puntapie.production.conf", force: true
  copy_file "config/puma.rb", force: true

  # Copy initial importmap with Hotwire libs, Bootstrap and Popper
  copy_file "config/importmap.rb", force: true

  # This file contains configuration for bootstrap and popper.js
  copy_file "config/initializers/assets.rb", force: true

  copy_file "config/initializers/sentry.rb", force: true
  copy_file "config/initializers/resend.rb", force: true
  copy_file "config/initializers/field_error_proc.rb", force: true

  template "README.md.tt", force: true

  # Copy everything from app folder to generated rails_app
  directory "app", force: true

  # Copy everything from .github folder to generated rails_app
  directory ".github", force: true

  directory "scripts", force: true

  copy_file ".rubocop.yml", force: true
  copy_file ".herb.yml", force: true
  copy_file ".nvmrc", force: true
  copy_file ".solargraph.yml", force: true

  copy_file "bin/setup-project-name.tt", "bin/setup-project-name", force: true
end

def configure_rspec
  generate "rspec:install"

  copy_file "spec/support/factory_bot.rb"
  copy_file "spec/support/database_cleaner.rb"
  copy_file "spec/support/request_spec_helper.rb"
  copy_file "spec/support/capybara_setup.rb"
  copy_file "spec/support/devise_testing_helpers.rb"
  copy_file "spec/rails_helper.rb", force: true
  copy_file "spec/spec_helper.rb", force: true

  directory "spec/requests", force: true
  directory "spec/factories", force: true
  directory "spec/mailers", force: true
  directory "spec/models", force: true
  directory "spec/assets", force: true
  directory "spec/config", force: true
  directory "spec/routing", force: true

  copy_file ".simplecov"
  copy_file ".spec", force: true
end

def add_action_mailer_configs
  # La plantilla de Rails ya define default_url_options en development: solo se cambia
  # el puerto al de Procfile.dev para no duplicar la línea.
  gsub_file "config/environments/development.rb",
            'config.action_mailer.default_url_options = { host: "localhost", port: 3000 }',
            'config.action_mailer.default_url_options = { host: "localhost", port: 3009 }'

  development_smtp_settings = <<~SMTP_SETTINGS
    config.action_mailer.delivery_method = :smtp
    config.action_mailer.smtp_settings = {
      address: "127.0.0.1",
      port: 1025
    }
    config.action_mailer.preview_paths << Rails.root.join("spec/mailers/previews")
  SMTP_SETTINGS

  environment(development_smtp_settings, env: "development")

  # production.rb de Rails 8 ya define default_url_options con example.com: se reemplaza el host.
  gsub_file "config/environments/production.rb",
            'config.action_mailer.default_url_options = { host: "example.com" }',
            'config.action_mailer.default_url_options = { host: "CHANGE-ME" }'

  environment("config.action_mailer.delivery_method = :resend", env: "production")
end

def setup_exception_handler
  development_exception_handler = <<~CONFIG
    config.exception_handler = {
      dev: false,
      exceptions: {
        "4xx" => { layout: "4xx" },
        "5xx" => { layout: "5xx" }
      }
    }
  CONFIG

  environment(development_exception_handler, env: "development")

  production_exception_handler = <<~CONFIG
    config.exception_handler = {
      exceptions: {
        "4xx" => { layout: "4xx" },
        "5xx" => { layout: "5xx" }
      }
    }
  CONFIG

  environment(production_exception_handler, env: "production")

  # Sin configuración en test, exception_handler usa el layout application, que falla sin current_user.
  environment(production_exception_handler, env: "test")
end

def add_organization_migration
  # Necesario para que el siguiente timestamp no sea igual.
  sleep(1)

  say("Ejecutando add_organization_migration", :yellow)

  timestamp = Time.now.utc.strftime("%Y%m%d%H%M%S")

  create_file "db/migrate/#{timestamp}_create_organizations.rb", <<~RUBY
    class CreateOrganizations < ActiveRecord::Migration[8.0]
      def change
        create_table :organizations do |t|
          t.string :name, null: false
          t.string :slug, null: false

          t.timestamps
        end
      end
    end
  RUBY

  # Necesario para que el siguiente timestamp no sea igual.
  sleep(2)
end

def add_invitation_migration
  say("Ejecutando add_invitation_migration", :yellow)

  timestamp = Time.now.utc.strftime("%Y%m%d%H%M%S")

  create_file "db/migrate/#{timestamp}_create_invitations.rb", <<~RUBY
    class CreateInvitations < ActiveRecord::Migration[8.0]
      def change
        create_table :invitations do |t|
          t.string :email
          t.string :uuid
          t.integer :from_membership_id
          t.references :organization, null: false, foreign_key: true

          t.timestamps
        end
      end
    end
  RUBY

  # Necesario para que el siguiente timestamp no sea igual.
  sleep(2)
end

def add_current_organization_to_user
  say("Ejecutando add_current_organization_to_user", :yellow)

  timestamp = Time.now.utc.strftime("%Y%m%d%H%M%S")

  create_file "db/migrate/#{timestamp}_add_current_organization_id_to_user.rb", <<~RUBY
    class AddCurrentOrganizationIdToUser < ActiveRecord::Migration[8.0]
      def change
        add_column :users, :current_organization_id, :integer
      end
    end
  RUBY

  # Necesario para que el siguiente timestamp no sea igual.
  sleep(2)
end

def add_role_migration
  say("Ejecutando add_role_migration", :yellow)

  timestamp = Time.now.utc.strftime("%Y%m%d%H%M%S")

  create_file "db/migrate/#{timestamp}_create_roles.rb", <<~RUBY
    class CreateRoles < ActiveRecord::Migration[8.0]
      def change
        create_table :roles do |t|
          t.string :name, null: false

          t.timestamps
        end
      end
    end
  RUBY

  # Necesario para que el siguiente timestamp no sea igual.
  sleep(2)
end

def add_membership_migration
  say("Ejecutando add_membership_migration", :yellow)

  timestamp = Time.now.utc.strftime("%Y%m%d%H%M%S")

  create_file "db/migrate/#{timestamp}_create_memberships.rb", <<~RUBY
    class CreateMemberships < ActiveRecord::Migration[8.0]
      def change
        create_table :memberships do |t|
          t.references :organization, null: false, foreign_key: true
          t.references :user, null: false, foreign_key: true
          t.references :invitation, foreign_key: true
          t.references :role, null: false, foreign_key: true

          t.timestamps
        end
      end
    end
  RUBY

  # Necesario para que el siguiente timestamp no sea igual.
  sleep(2)
end

def add_owner_to_organizations
  say("Ejecutando add_owner_to_organizations", :yellow)

  timestamp = Time.now.utc.strftime("%Y%m%d%H%M%S")

  create_file "db/migrate/#{timestamp}_add_owner_to_organizations.rb", <<~RUBY
    class AddOwnerToOrganizations < ActiveRecord::Migration[8.0]
      def change
        add_reference :organizations, :owner, foreign_key: { to_table: :users }, null: true
      end
    end
  RUBY

  # Necesario para que el siguiente timestamp no sea igual.
  sleep(2)
end

def add_confirmable_to_users
  say("Ejecutando add_confirmable_to_users", :yellow)

  timestamp = Time.now.utc.strftime("%Y%m%d%H%M%S")

  create_file "db/migrate/#{timestamp}_add_confirmable_to_users.rb", <<~RUBY
    class AddConfirmableToUsers < ActiveRecord::Migration[8.0]
      def change
        add_column :users, :confirmation_token, :string
        add_column :users, :confirmed_at, :datetime
        add_column :users, :confirmation_sent_at, :datetime
        add_column :users, :unconfirmed_email, :string

        add_index :users, :confirmation_token, unique: true
      end
    end
  RUBY

  # Necesario para que el siguiente timestamp no sea igual.
  sleep(2)
end

def add_plan_migration
  say("Ejecutando add_plan_migration", :yellow)

  timestamp = Time.now.utc.strftime("%Y%m%d%H%M%S")

  create_file "db/migrate/#{timestamp}_create_plans.rb", <<~RUBY
    class CreatePlans < ActiveRecord::Migration[8.0]
      def change
        create_table :plans do |t|
          t.string :code, null: false
          t.string :name, null: false
          t.text :description
          t.integer :max_members, default: 1
          t.boolean :active, default: true

          t.timestamps
        end

        add_index :plans, :code, unique: true
      end
    end
  RUBY

  # Necesario para que el siguiente timestamp no sea igual.
  sleep(2)
end

def copy_organization_models
  copy_file "app/models/organization.rb"
  copy_file "app/models/invitation.rb"
  copy_file "app/models/role.rb"
  copy_file "app/models/membership.rb"
  copy_file "app/models/user.rb", force: true
  copy_file "app/models/plan.rb"
end

def copy_organization_rakes
  copy_file "lib/tasks/initial_setup.rake"
end

def setup_log_rotate
  gsub_file(
    "config/environments/production.rb",
    "Log to STDOUT with the current request id as a default log tag.",
    "Log to production.log, rotated daily, with the current request id as a default log tag."
  )
  gsub_file(
    "config/environments/production.rb",
    "config.logger   = ActiveSupport::TaggedLogging.logger(STDOUT)",
    'config.logger   = ActiveSupport::TaggedLogging.logger("log/production.log", "daily")'
  )
end

# Setup starts from here
add_template_repository_to_source_path

# El deploy es por SSH (scripts/). Sin esto rails new 8.0 corre `kamal init`, que falla porque
# Gemfile.tt no trae kamal.
self.options = options.merge(skip_kamal: true).freeze

template "Gemfile.tt", force: true
# El Gemfile lee la versión de Ruby de .ruby-version; se copia antes del bundle install.
copy_file ".ruby-version", force: true
copy_file "mise.toml", force: true

# Sprockets no arranca sin manifest.js, y rails new arranca la app (importmap:install) antes de after_bundle.
copy_file "app/assets/config/manifest.js"

after_bundle do
  set_application_name
  silence_dart_sass_warnings
  configure_sprockets
  disable_default_generators
  stop_spring
  add_users
  add_authorization
  add_solid_trifecta
  set_locales

  copy_templates

  configure_rspec
  add_action_mailer_configs
  setup_exception_handler

  add_organization_migration
  add_invitation_migration
  add_current_organization_to_user
  add_role_migration
  add_membership_migration
  add_owner_to_organizations
  add_confirmable_to_users
  add_plan_migration

  copy_organization_models
  copy_organization_rakes

  setup_log_rotate

  run "bundle lock --add-platform x86_64-linux"

  # .rubocop.yml hereda de .rubocop_todo.yml; se genera para que la app nazca sin offenses
  create_file ".rubocop_todo.yml", "", force: true
  run "bundle exec rubocop --auto-gen-config --no-exclude-limit"

  unless ENV["SKIP_GIT"]
    git :init
    git add: "."

    # git commit will fail if user.email is not configured
    begin
      git commit: %( -m 'Initial commit' )
    rescue StandardError => e
      puts e.message
    end
  end

  say "To get started with your new app:", :green
  say "  cd #{app_name}"
  say
  say "Update config/database.yml with your database credentials", :yellow
  say
  say "  bundle exec rails db:prepare", :cyan
  say "  bundle exec rails setup:run", :cyan
  say
  say "Customize Procfile.dev and then run", :yellow
  say "  foreman start", :cyan
  say
  say "Personaliza el nombre del proyecto:", :green
  say "  bash bin/setup-project-name", :cyan
  say
  say "Configura los secrets para el despliegue con GitHub Actions:", :yellow
  say "  bash scripts/set_repo_secrets.sh", :cyan
end

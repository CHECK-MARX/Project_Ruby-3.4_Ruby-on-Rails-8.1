namespace :code_universe do
  desc "Create the initial administrator"
  task create_admin: :environment do
    require "io/console"

    email = ENV.fetch("CODE_UNIVERSE_ADMIN_EMAIL")
    password = ENV["CODE_UNIVERSE_ADMIN_PASSWORD"]
    if password.blank? && $stdin.tty?
      password = $stdin.getpass("Admin password: ")
    end
    abort "An administrator password is required." if password.blank?
    abort "This email is already registered." if User.exists?(email_address: email)

    User.create!(email_address: email, password: password, role: :admin)
    puts "Administrator created."
  end
end

module Accounts
  class User < BaseUser
    def active?
      true
    end
  end
end

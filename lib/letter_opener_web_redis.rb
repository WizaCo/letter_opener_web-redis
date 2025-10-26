# frozen_string_literal: true

require 'letter_opener_web'
require 'letter_opener_web/redis_letter'
require 'letter_opener_web/redis_message'
require 'letter_opener_web/redis_delivery_method'

# Add Redis-specific configuration to LetterOpenerWeb::Config immediately
LetterOpenerWeb::Config.class_eval do
  attr_accessor :redis_url, :redis_namespace

  # Set default Redis namespace
  def redis_namespace
    @redis_namespace ||= 'letter_opener'
  end
end

module LetterOpenerWeb
  module RedisStorage
    class Railtie < Rails::Railtie
      initializer 'letter_opener_web_redis.configure' do
        # Register custom delivery method that uses RedisDeliveryMethod
        ActionMailer::Base.add_delivery_method(
          :letter_opener_web_redis,
          LetterOpenerWeb::RedisDeliveryMethod,
          location: Rails.root.join('tmp', 'letter_opener')
        )
      end
    end
  end
end

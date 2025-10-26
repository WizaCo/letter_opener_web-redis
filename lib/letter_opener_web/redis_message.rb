# frozen_string_literal: true

require 'letter_opener'
require 'json'
require 'base64'

module LetterOpenerWeb
  # Extends LetterOpener::Message to store email content in Redis
  #
  # This class intercepts the message delivery and stores the generated
  # HTML files and attachments in Redis instead of keeping them on local disk.
  class RedisMessage < LetterOpener::Message
    def render
      # Call parent to generate the HTML files locally first
      super

      # Store in Redis
      store_in_redis

      # Clean up local files after storing
      cleanup_local_files
    end

    private

    attr_reader :location

    def store_in_redis
      store_html_files
      store_attachments
      store_metadata
      register_letter_id
    end

    def store_html_files
      %w[rich plain].each do |style|
        file_path = "#{location}/#{style}.html"
        next unless File.exist?(file_path)

        content = File.read(file_path)
        redis.set("#{key_prefix}letter:#{letter_id}:#{style}", content)
      end
    end

    def store_attachments
      attachments_dir = "#{location}/attachments"
      return unless Dir.exist?(attachments_dir)

      attachment_data = {}

      Dir.glob("#{attachments_dir}/*").each do |file_path|
        filename = File.basename(file_path)

        # Store attachment content as base64
        content = File.binread(file_path)
        encoded = Base64.strict_encode64(content)

        redis.set("#{key_prefix}letter:#{letter_id}:attachment:#{filename}", encoded)

        # Track attachment in metadata
        attachment_data[filename] = filename
      end

      @attachment_data = attachment_data
    end

    def store_metadata
      metadata = {
        id: letter_id,
        sent_at: Time.now.iso8601,
        attachments: @attachment_data || {}
      }

      redis.set("#{key_prefix}letter:#{letter_id}:metadata", metadata.to_json)
    end

    def register_letter_id
      redis.sadd("#{key_prefix}letters:ids", letter_id)
    end

    def cleanup_local_files
      FileUtils.rm_rf(location)
    end

    def letter_id
      @letter_id ||= File.basename(location)
    end

    def redis
      @redis ||= Redis.new(
        url: LetterOpenerWeb.config.redis_url,
        timeout: 5
      )
    end

    def key_prefix
      namespace = LetterOpenerWeb.config.redis_namespace
      namespace ? "#{namespace}:" : ''
    end
  end
end

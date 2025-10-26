# frozen_string_literal: true

require 'redis'
require 'json'

module LetterOpenerWeb
  # Redis-based Letter implementation
  #
  # Stores and retrieves letters from Redis instead of the local filesystem.
  # Letters are stored as Redis hashes with the following structure:
  #   - letter:{id}:plain - Plain text HTML
  #   - letter:{id}:rich - Rich HTML
  #   - letter:{id}:metadata - JSON with id, sent_at, attachments
  #   - letter:{id}:attachment:{filename} - Attachment content
  #   - letters:ids - Set of all letter IDs
  class RedisLetter
    include LetterOpenerWeb::LetterInterface

    def self.redis
      @redis ||= Redis.new(
        url: LetterOpenerWeb.config.redis_url,
        timeout: 5
      )
    end

    def self.key_prefix
      namespace = LetterOpenerWeb.config.redis_namespace
      namespace ? "#{namespace}:" : ''
    end

    def self.search
      letter_ids = redis.smembers("#{key_prefix}letters:ids")

      letters = letter_ids.map do |id|
        metadata = redis.get("#{key_prefix}letter:#{id}:metadata")
        next unless metadata

        data = JSON.parse(metadata)
        new(id: data['id'], sent_at: Time.parse(data['sent_at']))
      end.compact

      letters.sort_by(&:sent_at).reverse
    end

    def self.find(id)
      new(id: id)
    end

    def self.destroy_all
      # Get all letter IDs
      letter_ids = redis.smembers("#{key_prefix}letters:ids")

      # Delete all keys associated with each letter
      letter_ids.each do |id|
        keys = redis.keys("#{key_prefix}letter:#{id}:*")
        redis.del(*keys) if keys.any?
      end

      # Clear the IDs set
      redis.del("#{key_prefix}letters:ids")
    end

    def initialize(params)
      @id = params.fetch(:id)
      @sent_at = params[:sent_at] || Time.now
    end

    def headers
      html = read_file('rich') if file_exists?('rich')
      html ||= read_file('plain')

      return 'UNABLE TO PARSE HEADERS' if html.blank?

      match_data = html.match(%r{<body>\s*<div[^>]+id="container">\s*<div[^>]+id="message_headers">\s*(<dl>.+</dl>)}m)
      return remove_attachments_link(match_data[1]).html_safe if match_data && match_data[1].present?

      'UNABLE TO PARSE HEADERS'
    end

    def plain_text
      @plain_text ||= adjust_link_targets(read_file('plain'))
    end

    def rich_text
      @rich_text ||= adjust_link_targets(read_file('rich'))
    end

    def attachments
      @attachments ||= begin
        metadata = redis.get("#{key_prefix}letter:#{id}:metadata")
        return {} unless metadata

        data = JSON.parse(metadata)
        data['attachments'] || {}
      end
    end

    def delete
      return unless valid?

      keys = redis.keys("#{key_prefix}letter:#{id}:*")
      redis.del(*keys) if keys.any?
      redis.srem("#{key_prefix}letters:ids", id)
    end

    def valid?
      file_exists?('rich') || file_exists?('plain')
    end

    def to_param
      id
    end

    def default_style
      file_exists?('rich') ? 'rich' : 'plain'
    end

    def send_attachment(controller, filename)
      return unless attachments.key?(filename)

      encoded = redis.get("#{key_prefix}letter:#{id}:attachment:#{filename}")
      return unless encoded

      content = Base64.strict_decode64(encoded)
      controller.send_data(content, filename: filename, type: 'application/octet-stream', disposition: 'inline')
    rescue ArgumentError
      nil
    end

    private

    def redis
      self.class.redis
    end

    def key_prefix
      self.class.key_prefix
    end

    def read_file(style)
      redis.get("#{key_prefix}letter:#{id}:#{style}") || ''
    end

    def file_exists?(style)
      redis.exists("#{key_prefix}letter:#{id}:#{style}") == 1
    end

    def remove_attachments_link(headers)
      xml = REXML::Document.new(headers)
      label_element = xml.root.elements.find { |e| e.get_text&.value&.match?(/attachments:/i) }

      if label_element
        xml.root.delete_element(label_element.next_element)
        xml.root.delete_element(label_element)
      end

      xml.to_s
    end

    def adjust_link_targets(contents)
      return contents if contents.blank?

      contents.scan(%r{<a\s[^>]+>(?:.|\s)*?</a>}).each do |link|
        fixed_link = fix_link_html(link)
        xml = REXML::Document.new(fixed_link).root
        next if xml.attributes['href'] =~ /(plain|rich).html/

        xml.attributes['target'] = '_blank'
        xml.add_text('') unless xml.text
        contents.gsub!(link, xml.to_s)
      end
      contents
    end

    def fix_link_html(link_html)
      link_html.dup.tap do |fixed_link|
        fixed_link.gsub!('<br>', '<br/>')
        fixed_link.scan(/<img(?:[^>]+?)>/).each do |img|
          fixed_img = img.dup
          fixed_img.gsub!(/>$/, '/>') unless img =~ %r{/>$}
          fixed_link.gsub!(img, fixed_img)
        end
      end
    end
  end
end

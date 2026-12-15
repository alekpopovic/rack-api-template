# frozen_string_literal: true

module RackApi
  class Modules
    attr_reader :catalog, :enabled

    def initialize(root = File.expand_path("../..", __dir__))
      @path = File.join(root, "config/modules.json")
      @catalog = Dir[File.join(root, "modules/*/module.json")].to_h do |path|
        [File.basename(File.dirname(path)), JSON.parse(File.read(path))]
      end
      @enabled = File.file?(@path) ? JSON.parse(File.read(@path)) : []
      @enabled.each { |name| resolve(name) }
    end

    def resolve(name, chain = [])
      raise ArgumentError, "Invalid module dependency" if chain.include?(name) || !catalog.key?(name)

      catalog[name].fetch("requires").flat_map { |dep| resolve(dep, chain + [name]) }.push(name).uniq
    end

    def change(name, install:)
      names = resolve(name)
      if install
        enabled.replace(enabled | names)
      else
        raise ArgumentError, "Disable dependent modules first" if (enabled - [name]).any? { |id| resolve(id).include?(name) }

        enabled.delete(name)
      end
      temp = "#{@path}.#{Process.pid}"
      File.write(temp, JSON.pretty_generate(enabled) + "\n")
      File.rename(temp, @path)
    end

    def environment(env)
      result = env.to_h.dup
      enabled.each do |name|
        catalog[name].fetch("settings").each { |key, value| result[key] = value }
      end
      result
    end

    def missing(env)
      enabled.flat_map { |id| catalog[id].fetch("credentials") }.uniq.select { |key| env[key].to_s.empty? }
    end
  end
end

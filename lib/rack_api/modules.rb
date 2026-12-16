# frozen_string_literal: true

module RackApi
  class Modules
    attr_reader :catalog, :enabled

    def initialize(root = File.expand_path("../..", __dir__))
      @root = root
      @path = File.join(root, "config/modules.json")
      @catalog = Dir[File.join(root, "modules/*/module.json")].to_h do |path|
        [File.basename(File.dirname(path)), JSON.parse(File.read(path))]
      end
      @enabled = File.file?(@path) ? JSON.parse(File.read(@path)) : []
      @enabled = plan(@enabled)
    end

    def plan(names)
      selected = names.flat_map { |name| resolve(name) }.uniq
      settings = {}
      selected.each do |name|
        spec = catalog.fetch(name)
        conflicts = spec.fetch("conflicts", []) & selected
        raise ArgumentError, "#{name} conflicts with #{conflicts.join(", ")}" unless conflicts.empty?

        spec.fetch("settings").each do |key, value|
          raise ArgumentError, "Conflicting setting #{key}" if settings.key?(key) && settings[key] != value

          settings[key] = value
        end
      end
      selected
    end

    def resolve(name, chain = [])
      raise ArgumentError, "Invalid module dependency #{(chain + [name]).join(" -> ")}" if chain.include?(name) || !catalog.key?(name)

      raise ArgumentError unless /\A[a-z][a-z0-9_]*\z/.match?(name)
      catalog[name].fetch("versions", {}).each do |dep, constraint|
        raise ArgumentError unless catalog[name].fetch("requires").include?(dep)
        version = Gem::Version.new(catalog.fetch(dep).fetch("version", "1.0.0"))
        raise ArgumentError, "Incompatible #{dep}" unless Gem::Requirement.new(constraint).satisfied_by?(version)
      end
      catalog[name].fetch("requires").flat_map { |dep| resolve(dep, chain + [name]) }.push(name).uniq
    end

    def files(pattern)
      enabled.flat_map { |id| Dir[File.join(@root, "modules", id, pattern)].sort }
    end

    def change(name, install:)
      names = resolve(name)
      if install
        enabled.replace(plan(enabled | names))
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

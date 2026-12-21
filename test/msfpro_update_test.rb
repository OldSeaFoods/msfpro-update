# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'minitest/autorun'
require 'open3'
require 'rbconfig'
require 'rubygems/package'
require 'tmpdir'
require 'zlib'

class MsfproUpdateTest < Minitest::Test
  SCRIPT = File.expand_path('../sources/msfpro-update', __dir__)

  def setup
    @tmp = Dir.mktmpdir('msfpro-update-test-')
    @pro_dir = File.join(@tmp, 'pro')
    @gem_root = File.join(
      @pro_dir,
      'apps/pro/vendor/bundle/ruby/3.3.0/gems/metasploit-framework-6.5.12'
    )
    @modules = File.join(@gem_root, 'modules')
    FileUtils.mkdir_p(@modules)

    @archive = File.join(@tmp, 'framework.tar.gz')
    build_archive(@archive, fixture_entries)
  end

  def teardown
    FileUtils.remove_entry(@tmp) if @tmp && File.exist?(@tmp)
  end

  def fixture_entries
    {
      'README.md' => "root readme\n",
      'modules/exploits/test/foo.rb' => "new exploit\n",
      'modules/auxiliary/scanner/bar.rb' => "new auxiliary\n",
      'modules/post/multi/post.rb' => "new post\n",
      'modules/payloads/singles/baz.rb' => "new payload\n",
      'modules/evasion/ev.rb' => "new evasion\n",
      'modules/nops/nop.rb' => "new nop\n",
      'modules/encoders/enc.rb' => "new encoder\n",
      'data/sample.txt' => "data\n",
      'scripts/sample.rb' => "script\n",
      'plugins/sample.rb' => "plugin\n"
    }
  end

  def build_archive(path, entries, top: 'metasploit-framework-test')
    Zlib::GzipWriter.open(path) do |gz|
      Gem::Package::TarWriter.new(gz) do |tar|
        tar.mkdir("#{top}/", 0o755)
        entries.each do |rel, content|
          full = "#{top}/#{rel}"
          tar.add_file_simple(full, 0o644, content.bytesize) do |io|
            io.write(content)
          end
        end
      end
    end
  end

  def run_cli(*args)
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, SCRIPT, *args)
    [stdout, stderr, status.exitstatus]
  end

  def metadata
    JSON.parse(File.read(File.join(@modules, '.msfpro-update.json')))
  end

  def test_version_help_and_list
    stdout, _stderr, status = run_cli('--version')
    assert_equal 0, status
    assert_includes stdout, 'msfpro-update 1.0.0'

    stdout, _stderr, status = run_cli('--list')
    assert_equal 0, status
    %w[exploits auxiliary post payloads encoders nops evasion data scripts plugins].each do |type|
      assert_includes stdout, type
    end

    stdout, _stderr, status = run_cli('--help')
    assert_equal 0, status
    assert_includes stdout, 'usage: msfpro-update'
    assert_includes stdout, '--offline-file'
  end

  def test_default_update_installs_module_types_and_preserves_custom_files
    FileUtils.mkdir_p(File.join(@modules, 'exploits/test'))
    File.write(File.join(@modules, 'exploits/test/foo.rb'), "old exploit\n")
    FileUtils.mkdir_p(File.join(@modules, 'auxiliary/custom'))
    File.write(File.join(@modules, 'auxiliary/custom/local.rb'), "custom\n")

    stdout, stderr, status = run_cli(
      '--pro-dir', @pro_dir,
      '--offline-file', @archive
    )

    assert_equal 0, status, stderr

    assert_equal "new exploit\n", File.read(File.join(@modules, 'exploits/test/foo.rb'))
    assert_equal "new auxiliary\n", File.read(File.join(@modules, 'auxiliary/scanner/bar.rb'))
    assert_equal "new post\n", File.read(File.join(@modules, 'post/multi/post.rb'))
    assert_equal "new payload\n", File.read(File.join(@modules, 'payloads/singles/baz.rb'))
    assert_equal "new evasion\n", File.read(File.join(@modules, 'evasion/ev.rb'))
    assert_equal "new nop\n", File.read(File.join(@modules, 'nops/nop.rb'))
    assert_equal "new encoder\n", File.read(File.join(@modules, 'encoders/enc.rb'))
    assert_equal "custom\n", File.read(File.join(@modules, 'auxiliary/custom/local.rb'))

    refute File.exist?(File.join(@gem_root, 'data/sample.txt'))
    refute File.exist?(File.join(@gem_root, 'scripts/sample.rb'))
    refute File.exist?(File.join(@gem_root, 'plugins/sample.rb'))

    meta = metadata
    assert_equal 'offline', meta['repo']
    assert_equal %w[exploits auxiliary post payloads encoders nops evasion], meta['categories']
    assert_equal 6, meta['counts']['new']
    assert_equal 1, meta['counts']['updated']
    assert_equal 0, meta['counts']['unchanged']
    assert_equal 7, meta['files'].size
    assert_includes meta['files'], 'modules/exploits/test/foo.rb'

    _stdout, check_err, check_status = run_cli(
      '--pro-dir', @pro_dir,
      '--offline-file', @archive,
      '--check'
    )
    assert_equal 1, check_status
    assert_includes check_err, 'Cannot compare'
  end

  def test_aliases_and_optional_extras_are_installed_in_expected_locations
    _stdout, stderr, status = run_cli(
      '--pro-dir', @pro_dir,
      '--offline-file', @archive,
      '--types', 'aux,payload',
      '--with-data', '--with-scripts', '--with-plugins'
    )

    assert_equal 0, status, stderr
    assert_equal "new auxiliary\n", File.read(File.join(@modules, 'auxiliary/scanner/bar.rb'))
    assert_equal "new payload\n", File.read(File.join(@modules, 'payloads/singles/baz.rb'))
    refute File.exist?(File.join(@modules, 'exploits/test/foo.rb'))

    assert_equal "data\n", File.read(File.join(@gem_root, 'data/sample.txt'))
    assert_equal "script\n", File.read(File.join(@gem_root, 'scripts/sample.rb'))
    assert_equal "plugin\n", File.read(File.join(@gem_root, 'plugins/sample.rb'))

    meta = metadata
    assert_equal %w[auxiliary payloads data scripts plugins], meta['categories']
  end

  def test_dry_run_does_not_modify_files
    FileUtils.mkdir_p(File.join(@modules, 'exploits/test'))
    File.write(File.join(@modules, 'exploits/test/foo.rb'), "old exploit\n")

    stdout, stderr, status = run_cli(
      '--pro-dir', @pro_dir,
      '--offline-file', @archive,
      '--dry-run'
    )

    assert_equal 0, status, stderr

    assert_equal "old exploit\n", File.read(File.join(@modules, 'exploits/test/foo.rb'))
    refute File.exist?(File.join(@modules, 'auxiliary/scanner/bar.rb'))
    refute File.exist?(File.join(@modules, '.msfpro-update.json'))
  end

  def test_clean_removes_only_stale_manifest_files
    FileUtils.mkdir_p(File.join(@modules, 'exploits/test'))
    stale = File.join(@modules, 'exploits/test/stale.rb')
    unmanaged = File.join(@modules, 'exploits/test/custom.rb')
    File.write(stale, "stale\n")
    File.write(unmanaged, "custom\n")

    File.write(
      File.join(@modules, '.msfpro-update.json'),
      JSON.pretty_generate(
        'tool' => 'msfpro-update',
        'ref' => 'old',
        'categories' => ['exploits'],
        'files' => ['modules/exploits/test/stale.rb']
      )
    )

    _stdout, stderr, status = run_cli(
      '--pro-dir', @pro_dir,
      '--offline-file', @archive,
      '--types', 'exploits',
      '--clean'
    )

    assert_equal 0, status, stderr
    refute File.exist?(stale)
    assert_equal "custom\n", File.read(unmanaged)
    assert_equal "new exploit\n", File.read(File.join(@modules, 'exploits/test/foo.rb'))
    refute_includes metadata['files'], 'modules/exploits/test/stale.rb'
  end

  def test_dest_override_installs_into_custom_directory
    dest = File.join(@tmp, 'custom', 'modules')
    _stdout, stderr, status = run_cli(
      '--dest', dest,
      '--offline-file', @archive,
      '--types', 'exploits'
    )

    assert_equal 0, status, stderr
    assert_equal "new exploit\n", File.read(File.join(dest, 'exploits/test/foo.rb'))
    assert File.exist?(File.join(dest, '.msfpro-update.json'))
  end

  def test_rejects_unsafe_archive_paths
    bad_archive = File.join(@tmp, 'bad.tar.gz')
    build_archive(
      bad_archive,
      { 'modules/exploits/../../evil.rb' => "evil\n" },
      top: 'metasploit-framework-test'
    )

    _stdout, stderr, status = run_cli(
      '--pro-dir', @pro_dir,
      '--offline-file', bad_archive
    )

    assert_equal 16, status
    assert_includes stderr, 'Unsafe path'
    refute File.exist?(File.join(@tmp, 'evil.rb'))
    refute File.exist?(File.join(@modules, 'evil.rb'))
  end

  def test_invalid_type_and_missing_offline_file_exit_with_documented_codes
    _stdout, stderr, status = run_cli(
      '--pro-dir', @pro_dir,
      '--offline-file', @archive,
      '--types', 'bogus'
    )
    assert_equal 2, status
    assert_includes stderr, "unknown content type 'bogus'"

    _stdout, stderr, status = run_cli(
      '--pro-dir', @pro_dir,
      '--offline-file', File.join(@tmp, 'missing.tar.gz')
    )
    assert_equal 14, status
    assert_includes stderr, 'Offline update file not found'
  end

  def test_missing_pro_install_exits_with_12
    _stdout, stderr, status = run_cli(
      '--pro-dir', File.join(@tmp, 'no-such-pro'),
      '--offline-file', @archive
    )
    assert_equal 12, status
    assert_includes stderr, 'Could not find a bundled Metasploit Framework gem'
  end
end

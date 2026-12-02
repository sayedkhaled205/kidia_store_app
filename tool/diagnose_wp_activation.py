"""Observe a failed activation in the disposable GitHub wp-env fixture only."""
import base64
import os
import subprocess


TRACE = r'''<?php
$report = static function ($phase, $data = array()) {
    fwrite(STDERR, 'MOBISHOP_ACTIVATION_TRACE ' . json_encode(array(
        'phase' => $phase, 'data' => $data,
    ), JSON_UNESCAPED_SLASHES) . PHP_EOL);
};
$report('require_loaded');
register_shutdown_function(static function () use ($report) {
    $report('shutdown', array(
        'last_error' => error_get_last(),
        'included_tail' => array_slice(get_included_files(), -18),
        'active_plugins' => function_exists('get_option') ? get_option('active_plugins') : null,
    ));
});
WP_CLI::add_hook('before_wp_load', static function () use ($report) {
    $report('before_wp_load');
});
WP_CLI::add_hook('after_wp_load', static function () use ($report) {
    $report('after_wp_load', array('active_plugins' => get_option('active_plugins')));
    foreach (array('activate_plugin', 'activate_mobishop/mobishop.php', 'activated_plugin') as $hook) {
        add_action($hook, static function ($plugin = '') use ($report, $hook) {
            $report($hook, array('plugin' => $plugin));
        }, -99999, 1);
    }
});
WP_CLI::add_hook('before_invoke:plugin activate', static function ($args) use ($report) {
    $report('before_invoke');
    return $args;
});
'''


def main():
    if os.environ.get('GITHUB_ACTIONS') != 'true':
        raise SystemExit('This diagnostic is restricted to the disposable CI fixture.')
    commands = [
        ['wp', 'option', 'get', 'active_plugins', '--format=json', '--skip-plugins', '--skip-themes'],
        ['php', '-r', "file_put_contents('/tmp/mobishop-activation-trace.php', base64_decode($argv[1], true));",
         base64.b64encode(TRACE.encode()).decode()],
        ['wp', 'plugin', 'activate', 'mobishop', '--debug', '--require=/tmp/mobishop-activation-trace.php'],
        ['wp', 'plugin', 'is-active', 'mobishop'],
    ]
    for command in commands:
        result = subprocess.run(['wp-env', 'run', 'cli', *command], check=False)
        print('Fixture diagnostic command exit:', result.returncode, flush=True)


if __name__ == '__main__':
    main()

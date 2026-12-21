package com.jisuanqi.zhushou.ui

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import android.view.MotionEvent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat
import androidx.fragment.app.Fragment
import com.jisuanqi.zhushou.R
import com.jisuanqi.zhushou.data.PrefsStore
import com.jisuanqi.zhushou.data.UpdateChecker
import com.jisuanqi.zhushou.data.WarpScanCoordinator
import com.jisuanqi.zhushou.data.WarpTransportProtocol
import com.jisuanqi.zhushou.data.usesWarpNodes
import com.jisuanqi.zhushou.databinding.ActivityMainBinding
import com.jisuanqi.zhushou.vpn.ConnectionState
import com.jisuanqi.zhushou.vpn.VegshVpnService
import com.jisuanqi.zhushou.vpn.VpnRuntimeState

class MainActivity : AppCompatActivity() {

    private lateinit var binding: ActivityMainBinding
    lateinit var prefsStore: PrefsStore
        private set

    private var waitingForFreshWarp = false
    private var clickSpeaker: ClickSpeaker? = null

    private val vpnPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { result ->
        if (result.resultCode == RESULT_OK) {
            startVegshService()
        } else {
            waitingForFreshWarp = false
        }
    }

    private val notificationPermissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { _ -> }

    var pendingAutoRefreshProton: Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        binding = ActivityMainBinding.inflate(layoutInflater)
        setContentView(binding.root)

        prefsStore = PrefsStore(this)
        clickSpeaker = ClickSpeaker(this)
        waitingForFreshWarp = savedInstanceState?.getBoolean(VegshVpnService.EXTRA_FRESH_WARP) == true
        WarpScanCoordinator.onAppLaunch(prefsStore, restoring = savedInstanceState != null)
        requestNotificationPermissionIfNeeded()

        if (savedInstanceState == null) {
            switchFragment(HomeFragment(), "计算器助手", null)
        }

        binding.bottomNav.setOnItemSelectedListener { item ->
            when (item.itemId) {
                R.id.nav_home -> {
                    switchFragment(HomeFragment(), "计算器助手", null)
                    true
                }
                R.id.nav_warp -> {
                    val title = if (prefsStore.getWarpProtocol() == WarpTransportProtocol.MASQUE) "MASQUE 节点" else "WARP 节点"
                    switchFragment(WarpNodesFragment(), title, null)
                    true
                }
                R.id.nav_vpngate -> {
                    switchFragment(VpnGateFragment(), "出口连接", null)
                    true
                }
                R.id.nav_apps -> {
                    switchFragment(PerAppFragment(), "分应用代理", null)
                    true
                }
                R.id.nav_about -> {
                    switchFragment(AboutFragment(), "设置", null)
                    true
                }
                else -> false
            }
        }
    }

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        // 只观察、不消费：先把事件交给正常分发，点击语音播报挂在上面
        val handled = super.dispatchTouchEvent(ev)
        try {
            clickSpeaker?.onTouchEvent(ev, binding.root)
        } catch (_: Throwable) {
        }
        return handled
    }

    /** 设置页关闭点击语音播报时调用，立即停掉正在播放的语音。 */
    fun stopClickSpeech() {
        clickSpeaker?.stopCurrent()
    }

    override fun onDestroy() {
        clickSpeaker?.release()
        clickSpeaker = null
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == Intent.ACTION_MAIN && intent.hasCategory(Intent.CATEGORY_LAUNCHER)) {
            WarpScanCoordinator.onAppLaunch(prefsStore, restoring = false)
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putBoolean(VegshVpnService.EXTRA_FRESH_WARP, waitingForFreshWarp)
        super.onSaveInstanceState(outState)
    }

    override fun onStart() {
        super.onStart()
        VpnRuntimeState.isUiInForeground = true
    }

    override fun onResume() {
        super.onResume()
        UpdateChecker.tryResumePendingInstall(this)
    }

    override fun onStop() {
        VpnRuntimeState.isUiInForeground = false
        super.onStop()
    }

    private fun switchFragment(fragment: Fragment, title: String, subtitle: String?) {
        binding.toolbar.title = title
        binding.toolbar.subtitle = subtitle
        supportFragmentManager.beginTransaction()
            .replace(R.id.fragmentContainer, fragment)
            .commit()
    }

    fun navigateToHome() {
        binding.bottomNav.selectedItemId = R.id.nav_home
    }

    fun navigateToExitConnections(autoRefreshProton: Boolean = false) {
        pendingAutoRefreshProton = autoRefreshProton
        if (binding.bottomNav.selectedItemId == R.id.nav_vpngate) {
            val current = supportFragmentManager.findFragmentById(R.id.fragmentContainer) as? VpnGateFragment
            if (autoRefreshProton && current != null) {
                pendingAutoRefreshProton = false
                current.triggerProtonRefreshAndExpand()
            }
        } else {
            binding.bottomNav.selectedItemId = R.id.nav_vpngate
        }
    }

    fun connectVpnNow() {
        // The permission dialog may outlive the entire scan, including an empty result.
        waitingForFreshWarp = prefsStore.getProxyMode().usesWarpNodes() &&
            WarpScanCoordinator.state.value.isScanning
        val prepareIntent = VpnService.prepare(this)
        if (prepareIntent != null) {
            vpnPermissionLauncher.launch(prepareIntent)
        } else {
            startVegshService()
        }
    }

    fun toggleVpnConnection() {
        val current = VpnRuntimeState.snapshot.value.state
        if (current == ConnectionState.CONNECTED ||
            current == ConnectionState.CONNECTING ||
            current == ConnectionState.STOPPING
        ) {
            stopVegshService()
            return
        }
        connectVpnNow()
    }

    private fun startVegshService() {
        val intent = Intent(this, VegshVpnService::class.java).apply {
            action = VegshVpnService.ACTION_START
            putExtra(VegshVpnService.EXTRA_FRESH_WARP, waitingForFreshWarp)
        }
        waitingForFreshWarp = false
        ContextCompat.startForegroundService(this, intent)
    }

    private fun stopVegshService() {
        val intent = Intent(this, VegshVpnService::class.java).apply {
            action = VegshVpnService.ACTION_STOP
        }
        startService(intent)
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.POST_NOTIFICATIONS
                ) != PackageManager.PERMISSION_GRANTED
            ) {
                notificationPermissionLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
    }
}

package com.google.android.projection.service;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.net.wifi.WifiManager;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Log;

import java.lang.reflect.Method;

/**
 * Update 30: wireless Android Auto at car start.
 *
 * At start-up the phone reconnects over Bluetooth and finishes the Android Auto version exchange
 * before the head unit's projection hotspot is up. GPM then reports the phone ready
 * (requestWLDeviceReadyStatusUpdate 1); the stock PhoneProjection sees isWifiApEnabled() false
 * ("APMode.UNKNOWN"), logs it and drops the request, and nothing asks again when the hotspot
 * comes up. Android Auto then only starts from the projection menu.
 *
 * GalReceiverService.requestWLDeviceReadyStatusUpdate calls onReady first. A wireless "ready"
 * sent while the hotspot is down is remembered; when the hotspot comes up (within 90 s) and no
 * session has started, it is sent again as not-ready then ready (PhoneProjection ignores a repeat
 * ready for a phone it already marks ready). A not-ready for that phone, or a session starting,
 * forgets it. Everything is by reflection and inside try/catch: on any failure it only logs.
 */
public final class LeafiaApRetry {
    static final String TAG = "LeafiaAA";
    static final String AP_CHANGED = "android.net.wifi.WIFI_AP_STATE_CHANGED";
    static final int AP_ENABLED = 13;
    static final long WINDOW_MS = 90000;
    static final long RESEND_DELAY_MS = 1500;

    static Object pending;
    static Object service;
    static long until;
    static boolean resending;
    static BroadcastReceiver rx;
    static Context rxContext;
    static final Handler main = new Handler(Looper.getMainLooper());

    private LeafiaApRetry() {}

    public static void onReady(Context svc, Object info, int ready) {
        try {
            if (resending || svc == null || info == null) return;
            if (transferType(info) == 0) return;               // USB: not ours
            synchronized (LeafiaApRetry.class) {
                if (ready != 1) {
                    if (pending != null && sameDevice(pending, info)) {
                        Log.i(TAG, "Leafia: phone not ready any more, hotspot retry dropped");
                        clear();
                    }
                    return;
                }
                if (apEnabled(svc)) {
                    if (pending != null) clear();
                    return;
                }
                pending = info;
                service = svc;
                until = SystemClock.elapsedRealtime() + WINDOW_MS;
                Log.i(TAG, "Leafia: phone ready for wireless Android Auto before the hotspot is up; "
                        + "will send ready again when it comes up");
                if (rx == null) {
                    rx = new BroadcastReceiver() {
                        @Override
                        public void onReceive(Context c, Intent i) {
                            if (i.getIntExtra("wifi_state", -1) == AP_ENABLED) {
                                main.removeCallbacks(RESEND);
                                main.postDelayed(RESEND, RESEND_DELAY_MS);
                            }
                        }
                    };
                    rxContext = svc.getApplicationContext();
                    rxContext.registerReceiver(rx, new IntentFilter(AP_CHANGED), null, main);
                }
                // the hotspot may have come up between the check and the registration
                main.postDelayed(CHECK, 3000);
            }
        } catch (Throwable t) {
            Log.w(TAG, "Leafia: hotspot retry setup failed: " + t);
        }
    }

    static final Runnable CHECK = new Runnable() {
        @Override
        public void run() {
            try {
                Object svc;
                synchronized (LeafiaApRetry.class) {
                    if (pending == null) return;
                    if (SystemClock.elapsedRealtime() > until) {
                        Log.i(TAG, "Leafia: hotspot not up within 90 s, retry dropped");
                        clear();
                        return;
                    }
                    svc = service;
                }
                if (apEnabled((Context) svc)) {
                    main.removeCallbacks(RESEND);
                    main.postDelayed(RESEND, RESEND_DELAY_MS);
                } else {
                    main.postDelayed(CHECK, 3000);
                }
            } catch (Throwable t) {
                Log.w(TAG, "Leafia: hotspot check failed: " + t);
            }
        }
    };

    static final Runnable RESEND = new Runnable() {
        @Override
        public void run() {
            Object info, svc;
            synchronized (LeafiaApRetry.class) {
                info = pending;
                svc = service;
                if (info == null) return;
                clear();
            }
            try {
                int status = gpmStatus(svc);
                if (status >= 3) {
                    Log.i(TAG, "Leafia: hotspot up, wireless session already starting (status " + status + ")");
                    return;
                }
                Log.i(TAG, "Leafia: hotspot up, sending wireless ready again (status " + status + ")");
                Method m = svc.getClass().getMethod("requestWLDeviceReadyStatusUpdate",
                        info.getClass(), int.class);
                resending = true;
                try {
                    m.invoke(svc, info, 0);
                    m.invoke(svc, info, 1);
                } finally {
                    resending = false;
                }
            } catch (Throwable t) {
                Log.w(TAG, "Leafia: hotspot retry failed: " + t);
            }
        }
    };

    /** Caller holds the class lock (or is the main thread with nothing pending). */
    static void clear() {
        pending = null;
        service = null;
        main.removeCallbacks(CHECK);
        main.removeCallbacks(RESEND);
        if (rx != null) {
            try {
                rxContext.unregisterReceiver(rx);
            } catch (Throwable ignored) {
            }
            rx = null;
            rxContext = null;
        }
    }

    static boolean apEnabled(Context c) throws Exception {
        WifiManager w = (WifiManager) c.getSystemService(Context.WIFI_SERVICE);
        return (Boolean) WifiManager.class.getMethod("isWifiApEnabled").invoke(w);
    }

    static int transferType(Object info) throws Exception {
        return (Integer) info.getClass().getMethod("getWLTransferType").invoke(info);
    }

    static boolean sameDevice(Object a, Object b) {
        try {
            Method s = a.getClass().getMethod("getWLDevSerialNum");
            Object x = s.invoke(a), y = s.invoke(b);
            if (x != null && y != null && !"".equals(x)) return x.equals(y);
            Method ad = a.getClass().getMethod("getWLDevBtAddr");
            Object p = ad.invoke(a), q = ad.invoke(b);
            return p != null && q != null && String.valueOf(p).equalsIgnoreCase(String.valueOf(q));
        } catch (Throwable t) {
            return false;
        }
    }

    static int gpmStatus(Object svc) throws Exception {
        return (Integer) svc.getClass().getMethod("getGpmStatus", boolean.class).invoke(svc, false);
    }
}

package com.dashpanda.voidads;

import android.app.Activity;
import android.util.Log;

import androidx.annotation.NonNull;
import androidx.collection.ArraySet;

import com.google.android.gms.ads.AdError;
import com.google.android.gms.ads.AdRequest;
import com.google.android.gms.ads.FullScreenContentCallback;
import com.google.android.gms.ads.LoadAdError;
import com.google.android.gms.ads.MobileAds;
import com.google.android.gms.ads.RequestConfiguration;
import com.google.android.gms.ads.interstitial.InterstitialAd;
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback;
import com.google.android.gms.ads.rewarded.RewardedAd;
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback;
import com.google.android.ump.ConsentInformation;
import com.google.android.ump.ConsentRequestParameters;
import com.google.android.ump.UserMessagingPlatform;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;

import java.util.Arrays;
import java.util.Set;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Rewarded + interstitial ads with Google UMP consent (GDPR / US states).
 * Flow: start() -> consent info update -> consent form if required ->
 * MobileAds.initialize (only once ads may be requested) -> "ready".
 * All SDK calls run on the UI thread; results come back as Godot signals.
 */
public class VoidAds extends GodotPlugin {
    private static final String TAG = "VoidAds";
    private ConsentInformation consent;
    private final AtomicBoolean sdkStarted = new AtomicBoolean(false);
    private RewardedAd rewarded;
    private InterstitialAd interstitial;
    private boolean rewardEarned = false;

    public VoidAds(Godot godot) {
        super(godot);
    }

    @NonNull
    @Override
    public String getPluginName() {
        return "VoidAds";
    }

    @NonNull
    @Override
    public Set<SignalInfo> getPluginSignals() {
        Set<SignalInfo> s = new ArraySet<>();
        s.add(new SignalInfo("ready", Boolean.class));                 // can_request_ads
        s.add(new SignalInfo("rewarded_loaded"));
        s.add(new SignalInfo("rewarded_failed", Integer.class));       // load error code
        s.add(new SignalInfo("rewarded_closed", Boolean.class));       // reward earned
        s.add(new SignalInfo("interstitial_loaded"));
        s.add(new SignalInfo("interstitial_failed", Integer.class));
        s.add(new SignalInfo("interstitial_closed"));
        s.add(new SignalInfo("privacy_closed"));
        return s;
    }

    private void ui(Runnable r) {
        Activity a = getActivity();
        if (a != null) a.runOnUiThread(r);
    }

    /** Consent first, then the SDK. test_device_ids: comma-separated hashed ids (may be ""). */
    @UsedByGodot
    public void start(boolean childDirected, String testDeviceIds) {
        ui(() -> {
            Activity a = getActivity();
            RequestConfiguration.Builder rc = MobileAds.getRequestConfiguration().toBuilder();
            if (childDirected) {
                rc.setTagForChildDirectedTreatment(RequestConfiguration.TAG_FOR_CHILD_DIRECTED_TREATMENT_TRUE);
            }
            if (testDeviceIds != null && !testDeviceIds.isEmpty()) {
                rc.setTestDeviceIds(Arrays.asList(testDeviceIds.split(",")));
            }
            MobileAds.setRequestConfiguration(rc.build());
            consent = UserMessagingPlatform.getConsentInformation(a);
            ConsentRequestParameters params = new ConsentRequestParameters.Builder()
                    .setTagForUnderAgeOfConsent(childDirected).build();
            consent.requestConsentInfoUpdate(a, params,
                    () -> UserMessagingPlatform.loadAndShowConsentFormIfRequired(a, formError -> {
                        if (formError != null) Log.w(TAG, "consent form: " + formError.getMessage());
                        startSdk();
                    }),
                    err -> {
                        Log.w(TAG, "consent update: " + err.getMessage());
                        startSdk();
                    });
            // consent from a previous session lets ads start right away
            if (consent.canRequestAds()) startSdk();
        });
    }

    private void startSdk() {
        boolean can = consent != null && consent.canRequestAds();
        if (!can) {
            emitSignal("ready", false);
            return;
        }
        if (sdkStarted.getAndSet(true)) return;
        new Thread(() -> MobileAds.initialize(getActivity(), status -> emitSignal("ready", true))).start();
    }

    @UsedByGodot
    public boolean canRequestAds() {
        return consent != null && consent.canRequestAds();
    }

    @UsedByGodot
    public boolean isPrivacyOptionsRequired() {
        return consent != null && consent.getPrivacyOptionsRequirementStatus()
                == ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED;
    }

    @UsedByGodot
    public void showPrivacyOptions() {
        ui(() -> UserMessagingPlatform.showPrivacyOptionsForm(getActivity(), e -> {
            emitSignal("privacy_closed");
            startSdk();
        }));
    }

    // --- rewarded ----------------------------------------------------------------

    @UsedByGodot
    public void loadRewarded(String unitId) {
        ui(() -> RewardedAd.load(getActivity(), unitId, new AdRequest.Builder().build(), new RewardedAdLoadCallback() {
            @Override
            public void onAdLoaded(@NonNull RewardedAd ad) {
                rewarded = ad;
                emitSignal("rewarded_loaded");
            }

            @Override
            public void onAdFailedToLoad(@NonNull LoadAdError e) {
                rewarded = null;
                emitSignal("rewarded_failed", e.getCode());
            }
        }));
    }

    @UsedByGodot
    public boolean isRewardedReady() {
        return rewarded != null;
    }

    @UsedByGodot
    public void showRewarded() {
        ui(() -> {
            RewardedAd ad = rewarded;
            if (ad == null) {
                emitSignal("rewarded_closed", false);
                return;
            }
            rewarded = null;
            rewardEarned = false;
            ad.setFullScreenContentCallback(new FullScreenContentCallback() {
                @Override
                public void onAdDismissedFullScreenContent() {
                    emitSignal("rewarded_closed", rewardEarned);
                }

                @Override
                public void onAdFailedToShowFullScreenContent(@NonNull AdError e) {
                    emitSignal("rewarded_closed", false);
                }
            });
            ad.show(getActivity(), item -> rewardEarned = true);
        });
    }

    // --- interstitial ------------------------------------------------------------

    @UsedByGodot
    public void loadInterstitial(String unitId) {
        ui(() -> InterstitialAd.load(getActivity(), unitId, new AdRequest.Builder().build(), new InterstitialAdLoadCallback() {
            @Override
            public void onAdLoaded(@NonNull InterstitialAd ad) {
                interstitial = ad;
                emitSignal("interstitial_loaded");
            }

            @Override
            public void onAdFailedToLoad(@NonNull LoadAdError e) {
                interstitial = null;
                emitSignal("interstitial_failed", e.getCode());
            }
        }));
    }

    @UsedByGodot
    public boolean isInterstitialReady() {
        return interstitial != null;
    }

    @UsedByGodot
    public void showInterstitial() {
        ui(() -> {
            InterstitialAd ad = interstitial;
            if (ad == null) {
                emitSignal("interstitial_closed");
                return;
            }
            interstitial = null;
            ad.setFullScreenContentCallback(new FullScreenContentCallback() {
                @Override
                public void onAdDismissedFullScreenContent() {
                    emitSignal("interstitial_closed");
                }

                @Override
                public void onAdFailedToShowFullScreenContent(@NonNull AdError e) {
                    emitSignal("interstitial_closed");
                }
            });
            ad.show(getActivity());
        });
    }
}

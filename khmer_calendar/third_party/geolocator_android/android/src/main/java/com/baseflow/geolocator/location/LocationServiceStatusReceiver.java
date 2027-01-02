package com.baseflow.geolocator.location;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.location.LocationManager;

import androidx.annotation.NonNull;

import io.flutter.plugin.common.EventChannel;

public class LocationServiceStatusReceiver extends BroadcastReceiver {
  @NonNull private final EventChannel.EventSink events;

  private ServiceStatus lastKnownServiceStatus;

  public LocationServiceStatusReceiver(@NonNull EventChannel.EventSink events) {
    this.events = events;
  }

  @Override
  public void onReceive(Context context, Intent intent) {
    if (LocationManager.PROVIDERS_CHANGED_ACTION.equals(intent.getAction())) {

      LocationManager locationManager =
          (LocationManager) context.getSystemService(Context.LOCATION_SERVICE);
      boolean isGpsEnabled = locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER);
      boolean isNetworkEnabled =
          locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER);

      if (isGpsEnabled || isNetworkEnabled) {
        if (lastKnownServiceStatus == null || lastKnownServiceStatus == ServiceStatus.disabled) {
          lastKnownServiceStatus = ServiceStatus.enabled;
          events.success(ServiceStatus.enabled.ordinal());
        }
      } else {
        if (lastKnownServiceStatus == null || lastKnownServiceStatus == ServiceStatus.enabled) {
          lastKnownServiceStatus = ServiceStatus.disabled;
          events.success(ServiceStatus.disabled.ordinal());
        }
      }
    }
  }
}

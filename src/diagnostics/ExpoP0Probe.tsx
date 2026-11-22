import React, { useState } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { Button, Host } from '@expo/ui/swift-ui';

/** Simulator-only P0 surface, no media, persistence, or production routing. */
export default function ExpoP0Probe() {
  const [count, setCount] = useState(0);
  return (
    <View style={styles.root}>
      <Text accessibilityLabel={`Expo P0 count ${count}`}>Expo P0 count {count}</Text>
      <Host style={styles.host} colorScheme="dark">
        <Button label="Expo P0 press" onPress={() => setCount(value => value + 1)} />
      </Host>
    </View>
  );
}
const styles = StyleSheet.create({
  root: { flex: 1, justifyContent: 'center', alignItems: 'center' },
  host: { width: 240, height: 80 },
});

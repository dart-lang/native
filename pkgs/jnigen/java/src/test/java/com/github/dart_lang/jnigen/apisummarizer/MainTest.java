// Copyright (c) 2026, the Dart project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

package com.github.dart_lang.jnigen.apisummarizer;

import static org.junit.Assert.*;

import com.github.dart_lang.jnigen.apisummarizer.doclet.SummarizerDoclet;
import com.github.dart_lang.jnigen.apisummarizer.util.ClassFinder;
import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.jar.JarEntry;
import java.util.jar.JarOutputStream;
import javax.tools.JavaFileObject;
import javax.tools.ToolProvider;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

public class MainTest {
  @Rule public TemporaryFolder tempFolder = new TemporaryFolder();

  private static final String BROKEN_MODULE_INFO =
      "module com.example.broken {\n  requires nonexistent.missing.module;\n}\n";

  private static final String SAMPLE_CLASS =
      "package com.example;\npublic class Sample {\n  public int value() { return 42; }\n}\n";

  @Test
  public void testRunDocletIgnoresModuleInfoInSourceDirectory() throws Exception {
    Path sourceDir = tempFolder.newFolder("src").toPath();
    Files.writeString(sourceDir.resolve("module-info.java"), BROKEN_MODULE_INFO);
    Path pkgDir = sourceDir.resolve("com/example");
    Files.createDirectories(pkgDir);
    Path sampleFile = pkgDir.resolve("Sample.java");
    Files.writeString(sampleFile, SAMPLE_CLASS);

    var javaDoc = ToolProvider.getSystemDocumentationTool();
    var fileManager = javaDoc.getStandardFileManager(null, null, null);
    var fileObjects =
        List.of(fileManager.getJavaFileObjects(sampleFile.toFile()).iterator().next());

    var options = new SummarizerOptions();
    options.sourcePath = sourceDir.toString();
    options.useModules = false;

    SummarizerDoclet.classes = null;
    var classes = Main.runDoclet(javaDoc, fileObjects, options);

    assertNotNull(classes);
    assertTrue(classes.containsKey("com.example.Sample"));
  }

  @Test
  public void testRunDocletIgnoresModuleInfoInSourcesJar() throws Exception {
    File jarFile = tempFolder.newFile("sample-sources.jar");
    try (var jar = new JarOutputStream(new FileOutputStream(jarFile))) {
      jar.putNextEntry(new JarEntry("module-info.java"));
      jar.write(BROKEN_MODULE_INFO.getBytes(StandardCharsets.UTF_8));
      jar.closeEntry();

      jar.putNextEntry(new JarEntry("com/example/Sample.java"));
      jar.write(SAMPLE_CLASS.getBytes(StandardCharsets.UTF_8));
      jar.closeEntry();
    }

    var javaDoc = ToolProvider.getSystemDocumentationTool();
    var sourceClasses = new LinkedHashMap<String, List<JavaFileObject>>();
    sourceClasses.put("com.example.Sample", null);
    ClassFinder.findJavaSources(
        sourceClasses,
        List.of(jarFile.getAbsolutePath()),
        javaDoc.getStandardFileManager(null, null, null));
    var fileObjects = sourceClasses.get("com.example.Sample");
    assertNotNull(fileObjects);

    var options = new SummarizerOptions();
    options.sourcePath = jarFile.getAbsolutePath();
    options.useModules = false;

    SummarizerDoclet.classes = null;
    var classes = Main.runDoclet(javaDoc, fileObjects, options);

    assertNotNull(classes);
    assertTrue(classes.containsKey("com.example.Sample"));
  }
}
